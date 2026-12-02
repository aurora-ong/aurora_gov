defmodule AuroraGov.Command.RegisterPersonTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.RegisterPerson
  alias AuroraGov.Event.PersonRegistered
  alias AuroraGov.Aggregate.Person

  describe "RegisterPerson command" do
    test "registra exitosamente una nueva persona con contraseña hasheada" do
      # Verifica que una persona nueva pueda registrarse y que su contraseña no quede en texto plano.
      command = %RegisterPerson{
        person_id: "person_alice",
        person_name: "Alice",
        person_mail: "alice@example.com",
        person_password: "password123"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, PersonRegistered, fn event ->
        assert event.person_id == "person_alice"
        assert event.person_name == "Alice"
        assert event.person_mail == "alice@example.com"
        assert is_binary(event.person_secret)
        assert event.person_secret != "password123"
        assert Pbkdf2.verify_pass("password123", event.person_secret)
      end)

      assert %Person{person_id: "person_alice"} = AuroraGov.aggregate_state(Person, "person_alice")
    end

    test "falla al registrar una persona si el ID ya existe" do
      # Asegura que no se puedan registrar dos personas con el mismo person_id.
      command = %RegisterPerson{
        person_id: "person_dup",
        person_name: "Original",
        person_mail: "orig@example.com",
        person_password: "password123"
      }

      assert :ok = dispatch_command(command)

      duplicate_command = %RegisterPerson{
        person_id: "person_dup",
        person_name: "Duplicado",
        person_mail: "dup@example.com",
        person_password: "password456"
      }

      assert {:error, :person_already_exists} = dispatch_command(duplicate_command)
    end

    test "valida formato de email y longitud mínima de contraseña mediante changeset" do
      # Comprueba las validaciones del comando RegisterPerson antes del despacho.
      invalid_changeset =
        RegisterPerson.new(%{
          person_id: "person_invalid",
          person_name: "Invalid",
          person_mail: "correo_sin_arroba",
          person_password: "123"
        })

      refute invalid_changeset.valid?
      assert Keyword.has_key?(invalid_changeset.errors, :person_mail)
      assert Keyword.has_key?(invalid_changeset.errors, :person_password)
    end
  end
end
