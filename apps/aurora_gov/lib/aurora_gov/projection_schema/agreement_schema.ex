defmodule AuroraGov.Projector.Model.Agreement do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:agreement_id, :string, autogenerate: false}
  schema "agreement_table" do
    field :title, :string
    field :valid_from, :date
    field :valid_until, :date
    field :body, :string
    field :status, Ecto.Enum, values: [:active, :repealed]
    field :version, :integer, default: 1
    field :repealed_at, :utc_datetime_usec

    field :created_at, :utc_datetime_usec
    field :updated_at, :utc_datetime_usec

    belongs_to :ou, AuroraGov.Projector.Model.OU,
      foreign_key: :ou_id,
      type: :string,
      references: :ou_id
  end

  def changeset(agreement, attrs) do
    agreement
    |> cast(attrs, [
      :agreement_id,
      :ou_id,
      :title,
      :valid_from,
      :valid_until,
      :body,
      :status,
      :version,
      :repealed_at,
      :created_at,
      :updated_at
    ])
    |> validate_required([
      :agreement_id,
      :ou_id,
      :title,
      :valid_from,
      :body,
      :status,
      :version,
      :created_at,
      :updated_at
    ])
  end

  @doc """
  Calcula el estado efectivo de un acuerdo respecto a la fecha actual:
    * `:repealed` - derogado explícitamente mediante poder de gobernanza.
    * `:scheduled` - activo pero con `valid_from` en el futuro.
    * `:expired` - activo pero con `valid_until` ya vencido.
    * `:active` - vigente en la fecha indicada.
  """
  def effective_status(%__MODULE__{status: :repealed}, _today), do: :repealed

  def effective_status(%__MODULE__{status: :active, valid_from: from, valid_until: until}, today) do
    cond do
      from && Date.compare(from, today) == :gt -> :scheduled
      until && Date.compare(until, today) == :lt -> :expired
      true -> :active
    end
  end

  def effective_status(%__MODULE__{} = agreement), do: effective_status(agreement, Date.utc_today())

  @doc """
  Retorna la cantidad de días restantes hasta la finalización si el acuerdo está vigente
  y tiene `valid_until` definido; en caso contrario retorna `nil`.
  """
  def days_until_expiration(agreement, today \\ Date.utc_today())

  def days_until_expiration(%__MODULE__{valid_until: nil}, _today), do: nil

  def days_until_expiration(%__MODULE__{valid_until: until} = agreement, today) do
    if effective_status(agreement, today) == :active do
      Date.diff(until, today)
    else
      nil
    end
  end
end
