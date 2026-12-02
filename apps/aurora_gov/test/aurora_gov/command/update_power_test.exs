defmodule AuroraGov.Command.UpdatePowerTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{RegisterPerson, CreateOU, StartMembership, PromoteMembership, UpdatePower}
  alias AuroraGov.Event.PowerUpdated
  alias AuroraGov.Aggregate.OU

  describe "UpdatePower command" do
    setup do
      # Prepara una persona (Alice) y una OU base para validar permisos y rangos al actualizar poder.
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
                 ou_description: "OU para pruebas de poder",
                 ou_goal: "Probar actualización de poder"
               })

      :ok
    end

    test "actualiza exitosamente el poder cuando el miembro tiene rango regular o senior" do
      # Un miembro promovido a regular puede establecer su sensibilidad para un poder.
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      command = %UpdatePower{
        person_id: "person_alice",
        ou_id: "root_ou",
        power_id: "org.ou.rename",
        power_value: 75
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, PowerUpdated, fn event ->
        assert event.person_id == "person_alice"
        assert event.ou_id == "root_ou"
        assert event.power_id == "org.ou.rename"
        assert event.power_value == 75
        assert event.power_updated_at != nil
      end)

      assert %OU{
               ou_power: %{
                 "org.ou.rename" => %{
                   "person_alice" => %OU.Power{
                     power_id: "org.ou.rename",
                     power_value: 75
                   }
                 }
               }
             } = AuroraGov.aggregate_state(OU, "root_ou")
    end

    test "falla si la OU no existe" do
      # Verifica que no se pueda actualizar poder en una OU inexistente.
      command = %UpdatePower{
        person_id: "person_alice",
        ou_id: "ou_inexistente",
        power_id: "org.ou.rename",
        power_value: 50
      }

      assert {:error, :ou_not_exists} = dispatch_command(command)
    end

    test "falla si la persona no es miembro de la OU" do
      # Solo los miembros de la OU pueden configurar su sensibilidad de poder.
      command = %UpdatePower{
        person_id: "person_alice",
        ou_id: "root_ou",
        power_id: "org.ou.rename",
        power_value: 50
      }

      assert {:error, :membership_not_found} = dispatch_command(command)
    end

    test "falla si el miembro tiene rango junior" do
      # Los miembros de rango junior no tienen permiso para ajustar sensibilidad de poder.
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})

      command = %UpdatePower{
        person_id: "person_alice",
        ou_id: "root_ou",
        power_id: "org.ou.rename",
        power_value: 50
      }

      assert {:error, :insufficient_power} = dispatch_command(command)
    end
  end
end
