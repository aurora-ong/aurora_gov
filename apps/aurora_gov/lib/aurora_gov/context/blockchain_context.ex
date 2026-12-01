defmodule AuroraGov.Context.BlockchainContext do
  @moduledoc """
  Contexto principal para acceder al historial inmutable (`gov_blockchain`) de la organización.
  Maneja:
    1. Timeline social filtrado (`:all` o `:ou`) y paginado con hidratación polimórfica.
    2. Historial indexado por entidad (`list_entity_history/3`) y por referencias GIN (`list_by_ref/3`).
    3. Auditoría técnica y trazabilidad por `correlation_id`.
  """

  import Ecto.Query, warn: false
  alias AuroraGov.Projector.Repo
  alias AuroraGov.Projector.Model.Block
  alias AuroraGov.Blockchain.Hydrator

  # ===================================================================
  # 1. TIMELINE SOCIAL (La vista del Usuario)
  # ===================================================================

  @doc """
  Retorna el muro de actividad paginado.

  ## Opciones:
    * `:scope` - `:all` (por defecto, muestra toda la actividad visible) o `:ou` (filtra por `ou_id`).
    * `:person_id` - si se informa, filtra los eventos relacionados con esa persona (`b.person_id == ^person_id`).
  """
  def list_timeline(ou_id, params \\ %{}, opts \\ []) do
    scope = Keyword.get(opts, :scope, :all)
    person_id = Keyword.get(opts, :person_id, nil)

    query =
      from(b in Block,
        where: b.is_visible == true,
        preload: [:person, :ou]
      )
      |> maybe_filter_ou(scope, ou_id)
      |> maybe_filter_person(person_id)

    query
    |> Flop.validate_and_run(params, for: Block)
    |> hydrate_flop_result()
  end

  defp maybe_filter_ou(query, :ou, ou_id) when is_binary(ou_id) and ou_id != "" do
    where(query, [b], b.ou_id == ^ou_id)
  end

  defp maybe_filter_ou(query, _scope, _ou_id), do: query

  defp maybe_filter_person(query, person_id) when is_binary(person_id) and person_id != "" do
    where(query, [b], b.person_id == ^person_id)
  end

  defp maybe_filter_person(query, _person_id), do: query

  # ===================================================================
  # 2. HISTORIAL POR ENTIDAD Y REFERENCIAS (Indexado)
  # ===================================================================

  @doc """
  Retorna el historial de eventos de una entidad específica usando el índice
  compuesto `[:entity_type, :entity_id, :index]`.
  """
  def list_entity_history(entity_type, entity_id, opts \\ [])
      when is_binary(entity_id) and entity_id != "" do
    limit = Keyword.get(opts, :limit, 50)
    type_str = to_string(entity_type)

    from(b in Block,
      where: b.entity_type == ^type_str and b.entity_id == ^entity_id,
      order_by: [desc: b.index],
      limit: ^limit,
      preload: [:person, :ou]
    )
    |> Repo.all()
    |> Hydrator.hydrate_blocks()
  end

  @doc """
  Busca eventos que contienen una referencia específica en `refs` usando el índice GIN.

  Ejemplos:
      list_by_ref("proposal_id", proposal_id)
      list_by_ref("project_id", project_id)
      list_by_ref("ledger_ids", [ledger_id])
  """
  def list_by_ref(ref_key, ref_value, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)
    ref_filter = %{to_string(ref_key) => ref_value}

    from(b in Block,
      where: fragment("? @> ?", b.refs, ^ref_filter),
      order_by: [desc: b.index],
      limit: ^limit,
      preload: [:person, :ou]
    )
    |> Repo.all()
    |> Hydrator.hydrate_blocks()
  end

  @doc """
  Retorna todos los eventos asociados o producidos por una propuesta.
  """
  def list_proposal_effects(proposal_id, opts \\ []) do
    list_by_ref("proposal_id", proposal_id, opts)
  end

  # ===================================================================
  # 3. AUDITORÍA GLOBAL (La vista del Auditor/Admin)
  # ===================================================================

  @doc """
  Lista bloques para auditoría técnica (incluyendo no visibles).
  """
  def list_audit_blocks(params \\ %{}) do
    from(b in Block, preload: [:person, :ou])
    |> Flop.validate_and_run(params, for: Block)
    |> hydrate_flop_result()
  end

  @doc """
  Busca un bloque específico por su índice.
  """
  def get_block!(index) do
    Repo.get!(Block, index)
    |> Repo.preload([:person, :ou])
    |> Hydrator.hydrate_block()
  end

  @doc """
  Busca un bloque por su Hash.
  """
  def get_block_by_hash(hash) do
    Repo.get_by(Block, hash: hash)
    |> Repo.preload([:person, :ou])
    |> Hydrator.hydrate_block()
  end

  @doc """
  Retorna la altura actual de la cadena.
  """
  def get_latest_block_height do
    from(b in Block, select: max(b.index)) |> Repo.one() || 0
  end

  # ===================================================================
  # 4. TRAZABILIDAD (Debugging de Procesos)
  # ===================================================================

  @doc """
  Reconstruye la historia de una transacción (`correlation_id`).
  """
  def get_process_trace(correlation_id) do
    from(b in Block,
      where: b.correlation_id == ^correlation_id,
      order_by: [asc: b.index],
      preload: [:person, :ou]
    )
    |> Repo.all()
    |> Hydrator.hydrate_blocks()
  end

  # ===================================================================
  # HELPERS
  # ===================================================================

  defp hydrate_flop_result({:ok, {blocks, meta}}) do
    {:ok, {Hydrator.hydrate_blocks(blocks), meta}}
  end

  defp hydrate_flop_result(error), do: error
end
