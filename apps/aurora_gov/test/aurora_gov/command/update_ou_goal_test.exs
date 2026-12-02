defmodule AuroraGov.Command.UpdateOUGoalTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{CreateOU, UpdateOUGoal}
  alias AuroraGov.Event.OUGoalUpdated
  alias AuroraGov.Aggregate.OU

  describe "UpdateOUGoal command" do
    setup do
      # Crea una OU base activa para probar actualizaciones de objetivo.
      create_ou_cmd = %CreateOU{
        ou_id: "root_ou",
        ou_name: "Root OU",
        ou_description: "Descripción inicial",
        ou_goal: "Objetivo inicial"
      }

      assert :ok = dispatch_command(create_ou_cmd)
      :ok
    end

    test "actualiza exitosamente el objetivo de una OU activa" do
      # Verifica que el objetivo de la OU se actualice en el evento y en el agregado.
      command = %UpdateOUGoal{
        ou_id: "root_ou",
        ou_goal: "Nuevo objetivo organizacional"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, OUGoalUpdated, fn event ->
        assert event.ou_id == "root_ou"
        assert event.ou_goal == "Nuevo objetivo organizacional"
      end)

      assert %OU{
               ou_id: "root_ou",
               ou_goal: "Nuevo objetivo organizacional",
               ou_status: :active
             } = AuroraGov.aggregate_state(OU, "root_ou")
    end

    test "falla al actualizar el objetivo si la OU no existe" do
      # Rechaza la actualización sobre una OU inexistente.
      command = %UpdateOUGoal{
        ou_id: "ou_inexistente",
        ou_goal: "Nuevo objetivo"
      }

      assert {:error, :ou_not_exists} = dispatch_command(command)
    end

    test "falla al actualizar si el objetivo nuevo es igual al actual" do
      # Evita generar eventos cuando el objetivo no ha cambiado.
      command = %UpdateOUGoal{
        ou_id: "root_ou",
        ou_goal: "Objetivo inicial"
      }

      assert {:error, :ou_goal_unchanged} = dispatch_command(command)
    end
  end
end
