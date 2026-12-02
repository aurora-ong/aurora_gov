defmodule AuroraGov.Command.ActivatePowerDelegationTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    ActivatePowerDelegation
  }

  alias AuroraGov.Event.PowerDelegationActivated
  alias AuroraGov.Aggregate.OU

  describe "ActivatePowerDelegation command" do
    setup do
      # Crea jerarquía root_ou -> root_ou.child_ou y registra a Alice y Bob.
      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_alice",
                 person_name: "Alice",
                 person_mail: "alice@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_bob",
                 person_name: "Bob",
                 person_mail: "bob@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou",
                 ou_name: "Root OU",
                 ou_description: "OU padre",
                 ou_goal: "Probar delegación"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou.child_ou",
                 ou_name: "Child OU",
                 ou_description: "OU hija",
                 ou_goal: "Destino de delegación"
               })

      :ok
    end

    test "activa exitosamente la delegación de poder desde un padre hacia una OU hija" do
      # Alice es miembro regular en root_ou y no pertenece a root_ou.child_ou, por lo que puede delegar.
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      command = %ActivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "root_ou.child_ou",
        power_id: "org.ou.rename"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, PowerDelegationActivated, fn event ->
        assert event.person_id == "person_alice"
        assert event.ou_id == "root_ou.child_ou"
        assert event.power_id == "org.ou.rename"
      end)

      assert %OU{
               ou_power_delegation: %{
                 "org.ou.rename" => delegations
               }
             } = AuroraGov.aggregate_state(OU, "root_ou.child_ou")

      assert MapSet.member?(delegations, "person_alice")
    end

    test "falla si la OU destino no existe" do
      command = %ActivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "ou_inexistente",
        power_id: "org.ou.rename"
      }

      assert {:error, :ou_not_exists} = dispatch_command(command)
    end

    test "falla si la OU destino es una OU raíz" do
      # No existe una unidad padre desde la cual delegar hacia una OU raíz.
      command = %ActivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "root_ou",
        power_id: "org.ou.rename"
      }

      assert {:error, :ou_is_root} = dispatch_command(command)
    end

    test "falla si la persona ya pertenece a la OU destino" do
      # Quien ya participa directamente en la OU hija no necesita delegar hacia ella.
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou.child_ou", person_id: "person_alice"})

      command = %ActivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "root_ou.child_ou",
        power_id: "org.ou.rename"
      }

      assert {:error, :user_belongs_to_delegated_ou} = dispatch_command(command)
    end

    test "falla si la persona no es miembro de la OU padre" do
      # Bob no es miembro de root_ou, por lo que no puede delegar hacia root_ou.child_ou.
      command = %ActivatePowerDelegation{
        person_id: "person_bob",
        ou_id: "root_ou.child_ou",
        power_id: "org.ou.rename"
      }

      assert {:error, :not_member_of_parent_ou} = dispatch_command(command)
    end

    test "falla si la persona tiene rango junior en la OU padre" do
      # Se requiere al menos rango regular o senior en la OU padre para delegar.
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_bob"})

      command = %ActivatePowerDelegation{
        person_id: "person_bob",
        ou_id: "root_ou.child_ou",
        power_id: "org.ou.rename"
      }

      assert {:error, :insufficient_rank_in_parent_ou} = dispatch_command(command)
    end
  end
end
