defmodule AuroraGov.Context.AgreementContext do
  @moduledoc """
  Contexto de lectura para el módulo de Acuerdos.

  Los acuerdos aplican a la unidad organizacional donde fueron promulgados y
  a todas sus subunidades descendientes (vía `AuroraGov.Utils.OUTree.ou_tree_list/1`).
  """

  import Ecto.Query, warn: false

  alias AuroraGov.Projector.Repo
  alias AuroraGov.Projector.Model.Agreement
  alias AuroraGov.Utils.OUTree
  alias AuroraGov.Context.BlockchainContext

  @doc """
  Lista todos los acuerdos aplicables a `ou_id` (propios y heredados de sus unidades padre),
  ordenados con los más recientes primero.
  """
  def list_agreements_for_ou(ou_id) when is_binary(ou_id) and ou_id != "" do
    ancestor_ids = OUTree.ou_tree_list(ou_id)

    Agreement
    |> where([a], a.ou_id in ^ancestor_ids)
    |> order_by([a], desc: a.valid_from, desc: a.created_at)
    |> preload(:ou)
    |> Repo.all()
  end

  def list_agreements_for_ou(_), do: []

  @doc """
  Lista únicamente los acuerdos promulgados directamente en `ou_id` (no derogados por defecto).
  Útil para selectores al editar o derogar en la unidad dueña.
  """
  def list_own_agreements(ou_id, opts \\ [])

  def list_own_agreements(ou_id, opts) when is_binary(ou_id) and ou_id != "" do
    include_repealed? = Keyword.get(opts, :include_repealed, false)

    query =
      Agreement
      |> where([a], a.ou_id == ^ou_id)
      |> order_by([a], asc: a.title)

    query =
      if include_repealed? do
        query
      else
        where(query, [a], a.status != :repealed)
      end

    Repo.all(query)
  end

  def list_own_agreements(_, _), do: []

  @doc """
  Obtiene un acuerdo por su ID con preload de su unidad organizacional.
  """
  def get_agreement(agreement_id) when is_binary(agreement_id) and agreement_id != "" do
    Agreement
    |> preload(:ou)
    |> Repo.get(agreement_id)
  end

  def get_agreement(_), do: nil

  @doc """
  Retorna el historial completo de eventos del acuerdo desde `gov_blockchain`,
  incluyendo la propuesta que promulgó, editó o derogó cada versión.
  """
  def list_agreement_history(agreement_id, opts \\ []) do
    BlockchainContext.list_entity_history("agreement", agreement_id, opts)
  end

  @doc """
  Cuenta la cantidad de acuerdos actualmente vigentes (`effective_status == :active`)
  aplicables a `ou_id` (propios y heredados de ancestros).
  """
  def count_active_agreements_by_ou(ou_id, today \\ Date.utc_today())

  def count_active_agreements_by_ou(ou_id, today)
      when is_binary(ou_id) and ou_id != "" do
    ancestor_ids = OUTree.ou_tree_list(ou_id)

    Agreement
    |> where(
      [a],
      a.ou_id in ^ancestor_ids and
        a.status == :active and
        a.valid_from <= ^today and
        (is_nil(a.valid_until) or a.valid_until >= ^today)
    )
    |> Repo.aggregate(:count, :agreement_id)
  end

  def count_active_agreements_by_ou(_, _), do: 0
end
