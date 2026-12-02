defmodule AuroraGov.Projector.Repo.Migrations.CreateAuthTables do
  use Ecto.Migration

  def change do

    create table(:auth_table, primary_key: false) do
      add :person_id, references(:person_table, [on_delete: :delete_all, column: :person_id, type: :string]), null: false
      add :context, :string, null: false
      add :token, :binary, null: false
      add :sent_to, :string


      add :session_id, :uuid

      add :status, :string
      add :expires_at, :utc_datetime_usec
      add :last_seen_at, :utc_datetime_usec
      add :ended_at, :utc_datetime_usec

      # Metadata
      add :browser, :string
      add :browser_version, :string
      add :platform, :string
      add :operating_system, :string
      add :device_type, :string
      add :known_browser, :boolean
      add :bot, :boolean

      timestamps(updated_at: false)
    end

    create index(:auth_table, [:person_id])
    create unique_index(:auth_table, [:context, :token])

    create unique_index(:auth_table, [:session_id], where: "session_id IS NOT NULL", name: :auth_table_unique_session_id_index)
  end
end
