defmodule AuroraGov.Command.DeactivatePowerDelegationTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    ActivatePowerDelegation,
    DeactivatePowerDelegation
  }

  alias AuroraGov.Event.PowerDelegationDeactivated
  alias AuroraGov.Aggregate.OU

  describe "DeactivatePowerDelegation command" do
    setup do
      # Crea jerarquía root_ou -> root_ou.child_ou y activa la delegación de Alice para poder desactivarla.
      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_alice",
                 person_name: "Alice",
                 person_mail: "alice@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou",
                 ou_name: "Root OU",
                 ou_description: "OU padre",
                 ou_goal: "Probar desactivación"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou.child_ou",
                 ou_name: "Child OU",
                 ou_description: "OU hija",
                 ou_goal: "Destino"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      assert :ok =
               dispatch_command(%ActivatePowerDelegation{
                 person_id: "person_alice",
                 ou_id: "root_ou.child_ou",
                 power_id: "org.ou.rename"
               })

      :ok
    end

    test "desactiva exitosamente una delegación de poder activa" do
      # Verifica que se emita el evento y se remueva a la persona del MapSet de delegaciones.
      command = %DeactivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "root_ou.child_ou",
        power_id: "org.ou.rename"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, PowerDelegationDeactivated, fn event ->
        assert event.person_id == "person_alice"
        assert event.ou_id == "root_ou.child_ou"
        assert event.power_id == "org.ou.rename"
      end)

      assert %OU{
               ou_power_delegation: %{
                 "org.ou.rename" => delegations
               }
             } = AuroraGov.aggregate_state(OU, "root_ou.child_ou")

      refute MapSet.member?(delegations, "person_alice")
    end

    test "falla si la OU no existe" do
      # Rechaza la desactivación sobre una OU inexistente.
      command = %DeactivatePowerDelegation{
        person_id: "person_alice",
        ou_id: "ou_inexistente",
        power_id: "org.ou.rename"
      }

      assert {:error, :ou_not_exists} = dispatch_command(command)
    end
  end
end
