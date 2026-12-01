defmodule AuroraGov.Projector.Repo.Migrations.AddBlockChain do
  use Ecto.Migration

  def change do
    create table(:gov_blockchain, primary_key: false) do
      add :index, :bigserial, null: false, primary_key: true
      add :hash, :string, null: false
      add :prev_hash, :string, null: false

      add :event_id, :uuid, null: false
      add :event_type, :string, null: false
      add :data, :map, null: false
      add :occurred_at, :utc_datetime_usec, null: false

      add :correlation_id, :uuid
      add :causation_id, :uuid

      add :is_visible, :boolean, default: true, null: false

      add :ou_id, :string
      add :person_id, :string

      add :entity_type, :string
      add :entity_id, :string
      add :refs, :map, default: %{}, null: false
      add :metadata, :map, default: %{}, null: false
    end

    create unique_index(:gov_blockchain, [:hash])

    create index(:gov_blockchain, [:ou_id, :index], where: "ou_id IS NOT NULL")

    create index(:gov_blockchain, [:person_id, :index], where: "person_id IS NOT NULL")

    create index(:gov_blockchain, [:entity_type, :entity_id, :index],
             where: "entity_type IS NOT NULL AND entity_id IS NOT NULL"
           )

    create index(:gov_blockchain, [:refs], using: :gin)

    create index(:gov_blockchain, [:correlation_id])

    create index(:gov_blockchain, [:event_id])
  end
end
