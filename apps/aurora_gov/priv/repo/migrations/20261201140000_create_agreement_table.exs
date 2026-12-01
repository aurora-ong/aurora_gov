defmodule AuroraGov.Projector.Repo.Migrations.CreateAgreementTable do
  use Ecto.Migration

  def change do
    create table(:agreement_table, primary_key: false) do
      add :agreement_id, :string, primary_key: true
      add :ou_id, :string, null: false
      add :title, :string, null: false
      add :valid_from, :date, null: false
      add :valid_until, :date, null: true
      add :body, :text, null: false
      add :status, :string, null: false
      add :version, :integer, null: false, default: 1
      add :repealed_at, :utc_datetime_usec, null: true
      add :created_at, :utc_datetime_usec
      add :updated_at, :utc_datetime_usec
    end

    create index(:agreement_table, [:ou_id])
    create index(:agreement_table, [:status])
    create index(:agreement_table, [:valid_from])
  end
end
