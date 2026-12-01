defmodule AuroraGov.Blockchain.Hydrator do
  @moduledoc """
  Hidratador polimórfico por lotes (sin N+1) para bloques de `gov_blockchain`.

  Para una lista de bloques resuelve:
    1. `block.data`: convierte el mapa JSONB al struct original del evento.
    2. `block.entity`: carga el modelo de lectura actual correspondiente a `(entity_type, entity_id)`.
    3. `block.hydrated_refs`: carga las entidades secundarias referenciadas en `block.refs`.

  Para agregar un nuevo módulo de dominio (ej. Acuerdos), basta añadir su entrada
  en `@entity_registry` (y opcionalmente en `@ref_registry`).
  """

  import Ecto.Query, warn: false

  alias AuroraGov.Projector.Repo
  alias AuroraGov.Projector.Model.{
    OU,
    Person,
    Proposal,
    OURole,
    Project,
    Task,
    Resource,
    Ledger,
    Transaction,
    Agreement
  }

  @entity_registry %{
    "ou" => {OU, :ou_id, :string},
    "person" => {Person, :person_id, :string},
    "proposal" => {Proposal, :proposal_id, :string},
    "role" => {OURole, :role_id, :string},
    "project" => {Project, :project_id, :string},
    "task" => {Task, :task_id, :string},
    "resource" => {Resource, :id, :string},
    "ledger" => {Ledger, :ledger_id, :string},
    "transaction" => {Transaction, :transaction_id, :uuid},
    "agreement" => {Agreement, :agreement_id, :string}
  }

  @single_ref_registry %{
    "proposal_id" => {"proposal", :proposal},
    "project_id" => {"project", :project},
    "task_id" => {"task", :task},
    "role_id" => {"role", :role},
    "resource_id" => {"resource", :resource},
    "ledger_id" => {"ledger", :ledger},
    "agreement_id" => {"agreement", :agreement},
    "destination_ou_id" => {"ou", :destination_ou},
    "ou_start_id" => {"ou", :ou_start},
    "ou_end_id" => {"ou", :ou_end}
  }

  @list_ref_registry %{
    "ledger_ids" => {"ledger", :ledgers},
    "resource_ids" => {"resource", :resources}
  }

  @doc """
  Hidrata una lista de bloques en lotes (como máximo 1 query SQL `IN (...)` por tipo presente).
  """
  def hydrate_blocks([]), do: []

  def hydrate_blocks(blocks) when is_list(blocks) do
    loaded =
      blocks
      |> collect_ids_by_type()
      |> fetch_all_by_type()

    Enum.map(blocks, &apply_hydration(&1, loaded))
  end

  @doc """
  Hidrata un único bloque (o devuelve `nil` si recibe `nil`).
  """
  def hydrate_block(nil), do: nil

  def hydrate_block(block) do
    [hydrated] = hydrate_blocks([block])
    hydrated
  end

  # ===========================================================================
  # Recolección y carga por lotes
  # ===========================================================================

  defp collect_ids_by_type(blocks) do
    Enum.reduce(blocks, %{}, fn block, acc ->
      acc = put_id(acc, block.entity_type, block.entity_id)
      refs = block.refs || %{}

      acc =
        Enum.reduce(@single_ref_registry, acc, fn {ref_key, {entity_type, _atom_key}}, inner_acc ->
          put_id(inner_acc, entity_type, Map.get(refs, ref_key))
        end)

      Enum.reduce(@list_ref_registry, acc, fn {ref_key, {entity_type, _atom_key}}, inner_acc ->
        case Map.get(refs, ref_key) do
          ids when is_list(ids) ->
            Enum.reduce(ids, inner_acc, &put_id(&2, entity_type, &1))

          _ ->
            inner_acc
        end
      end)
    end)
  end

  defp put_id(acc, entity_type, id)
       when is_binary(entity_type) and is_binary(id) and id != "" do
    if Map.has_key?(@entity_registry, entity_type) do
      Map.update(acc, entity_type, MapSet.new([id]), &MapSet.put(&1, id))
    else
      acc
    end
  end

  defp put_id(acc, _entity_type, _id), do: acc

  defp fetch_all_by_type(ids_by_type) do
    Enum.reduce(ids_by_type, %{}, fn {entity_type, id_set}, acc ->
      {schema, pk_field, pk_type} = Map.fetch!(@entity_registry, entity_type)
      ids = filter_valid_ids(MapSet.to_list(id_set), pk_type)

      if ids == [] do
        acc
      else
        rows =
          from(e in schema, where: field(e, ^pk_field) in ^ids)
          |> Repo.all()

        Enum.reduce(rows, acc, fn row, inner_acc ->
          key = {entity_type, to_string(Map.get(row, pk_field))}
          Map.put(inner_acc, key, row)
        end)
      end
    end)
  end

  defp filter_valid_ids(ids, :uuid) do
    Enum.filter(ids, fn id -> match?({:ok, _}, Ecto.UUID.cast(id)) end)
  end

  defp filter_valid_ids(ids, _), do: ids

  # ===========================================================================
  # Aplicación de hidratación por bloque
  # ===========================================================================

  defp apply_hydration(block, loaded) do
    refs = block.refs || %{}
    entity = Map.get(loaded, {block.entity_type, block.entity_id})

    hydrated_refs =
      %{}
      |> hydrate_single_refs(refs, loaded)
      |> hydrate_list_refs(refs, loaded)

    %{
      block
      | data: hydrate_event_data(block.event_type, block.data),
        entity: entity,
        hydrated_refs: hydrated_refs
    }
  end

  defp hydrate_single_refs(acc, refs, loaded) do
    Enum.reduce(@single_ref_registry, acc, fn {ref_key, {entity_type, atom_key}}, inner_acc ->
      case Map.get(refs, ref_key) do
        id when is_binary(id) and id != "" ->
          case Map.get(loaded, {entity_type, id}) do
            nil -> inner_acc
            record -> Map.put(inner_acc, atom_key, record)
          end

        _ ->
          inner_acc
      end
    end)
  end

  defp hydrate_list_refs(acc, refs, loaded) do
    Enum.reduce(@list_ref_registry, acc, fn {ref_key, {entity_type, atom_key}}, inner_acc ->
      case Map.get(refs, ref_key) do
        ids when is_list(ids) and ids != [] ->
          records =
            ids
            |> Enum.map(&Map.get(loaded, {entity_type, &1}))
            |> Enum.reject(&is_nil/1)

          if records == [], do: inner_acc, else: Map.put(inner_acc, atom_key, records)

        _ ->
          inner_acc
      end
    end)
  end

  defp hydrate_event_data(_event_type, %_struct{} = data), do: data

  defp hydrate_event_data(event_type, %{} = data) when is_binary(event_type) do
    module = String.to_existing_atom(event_type)
    struct_keys = Map.keys(struct(module)) |> List.delete(:__struct__)

    atom_data =
      data
      |> Enum.reduce(%{}, fn {k, v}, acc ->
        case to_existing_atom_safe(k) do
          {:ok, atom_key} -> Map.put(acc, atom_key, v)
          :error -> acc
        end
      end)
      |> Map.take(struct_keys)

    struct(module, atom_data)
  rescue
    _ -> data
  end

  defp hydrate_event_data(_event_type, data), do: data

  defp to_existing_atom_safe(k) when is_atom(k), do: {:ok, k}

  defp to_existing_atom_safe(k) when is_binary(k) do
    {:ok, String.to_existing_atom(k)}
  rescue
    ArgumentError -> :error
  end

  defp to_existing_atom_safe(_), do: :error
end
