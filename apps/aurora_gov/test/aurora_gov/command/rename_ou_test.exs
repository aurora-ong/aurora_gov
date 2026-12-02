defmodule AuroraGov.Command.RenameOUTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{CreateOU, RenameOU}
  alias AuroraGov.Event.OURenamed
  alias AuroraGov.Aggregate.OU

  describe "RenameOU command" do
    setup do
      # Crea una OU base activa para probar los cambios de nombre.
      create_ou_cmd = %CreateOU{
        ou_id: "root_ou",
        ou_name: "Nombre Inicial",
        ou_description: "Descripción inicial",
        ou_goal: "Objetivo inicial"
      }

      assert :ok = dispatch_command(create_ou_cmd)
      :ok
    end

    test "renombra exitosamente una OU activa" do
      # Verifica que el nombre visible de la OU cambie en el evento y en el estado del agregado.
      command = %RenameOU{
        ou_id: "root_ou",
        ou_name: "Nombre Actualizado"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, OURenamed, fn event ->
        assert event.ou_id == "root_ou"
        assert event.ou_name == "Nombre Actualizado"
      end)

      assert %OU{
               ou_id: "root_ou",
               ou_name: "Nombre Actualizado",
               ou_status: :active
             } = AuroraGov.aggregate_state(OU, "root_ou")
    end

    test "falla al renombrar si la OU no existe" do
      # Evita renombrar una unidad organizacional inexistente.
      command = %RenameOU{
        ou_id: "ou_inexistente",
        ou_name: "Nuevo Nombre"
      }

      assert {:error, :ou_not_exists} = dispatch_command(command)
    end

    test "falla al renombrar si el nombre nuevo es igual al actual" do
      # Evita emitir eventos redundantes cuando no hay cambio real en el nombre.
      command = %RenameOU{
        ou_id: "root_ou",
        ou_name: "Nombre Inicial"
      }

      assert {:error, :ou_name_unchanged} = dispatch_command(command)
    end

    test "valida longitud del nombre mediante changeset" do
      # Valida la restricción de longitud (mínimo 3, máximo 30 caracteres) en RenameOU.
      short_cs = RenameOU.new(%{ou_id: "root_ou", ou_name: "ab"})
      refute short_cs.valid?
      assert Keyword.has_key?(short_cs.errors, :ou_name)
    end
  end
end
