defprotocol AuroraGov.Blockchain.EventMeta do
  @moduledoc """
  Protocolo extensible para extraer metadatos indexables de cada evento de dominio
  destinado a `gov_blockchain`.

  Cada implementación retorna un mapa con las claves opcionales:
    * `:entity_type` - tipo del sujeto principal (ej. `"proposal"`, `"project"`, `"task"`, `"role"`)
    * `:entity_id` - identificador del sujeto principal
    * `:ou_id` - unidad organizacional principal (`nil` si el evento es global)
    * `:person_id` - persona involucrada (`nil` si no aplica)
    * `:refs` - mapa de referencias secundarias indexado con GIN
    * `:is_visible` - si el evento es visible en el timeline social (default `true`)
    * `:redacted_fields` - lista de campos sensibles a excluir de `data` y del hash (default `[]`)
  """

  @fallback_to_any true

  @spec extract(struct() | map()) :: map()
  def extract(event)
end

defmodule AuroraGov.Blockchain.EventMeta.Helpers do
  @moduledoc false

  def non_empty(val) when is_binary(val) and val != "", do: val
  def non_empty(_), do: nil

  def compact_refs(map) when is_map(map) do
    map
    |> Enum.reject(fn {_k, v} -> v in [nil, "", []] end)
    |> Map.new()
  end

  def extract_entry_field(entries, key) when is_list(entries) do
    str_key = to_string(key)

    entries
    |> Enum.map(fn
      %{} = entry -> Map.get(entry, key) || Map.get(entry, str_key)
      _ -> nil
    end)
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.uniq()
  end

  def extract_entry_field(_, _), do: []
end

# =============================================================================
# Fallback genérico (Any)
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta, for: Any do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(%{} = event) do
    ou_id =
      Map.get(event, :proposal_ou_end_id) ||
        Map.get(event, :ou_id)

    %{
      entity_type: nil,
      entity_id: nil,
      ou_id: Helpers.non_empty(ou_id),
      person_id: Helpers.non_empty(Map.get(event, :person_id)),
      refs: Helpers.compact_refs(%{"proposal_id" => Map.get(event, :proposal_id)}),
      is_visible: true,
      redacted_fields: []
    }
  end

  def extract(_), do: %{refs: %{}, is_visible: true, redacted_fields: []}
end

# =============================================================================
# 1. Unidades Organizacionales (OU)
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.OUCreated,
    AuroraGov.Event.OURenamed,
    AuroraGov.Event.OUGoalUpdated,
    AuroraGov.Event.OUAvatarUpdated
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(%{ou_id: ou_id}) do
    id = Helpers.non_empty(ou_id)

    %{
      entity_type: "ou",
      entity_id: id,
      ou_id: id,
      person_id: nil,
      refs: %{},
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 2. Personas
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.PersonRegistered do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(%{person_id: person_id}) do
    id = Helpers.non_empty(person_id)

    %{
      entity_type: "person",
      entity_id: id,
      ou_id: nil,
      person_id: id,
      refs: %{},
      is_visible: true,
      redacted_fields: [:person_secret]
    }
  end
end

# =============================================================================
# 3. Membresías
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.MembershipStarted,
    AuroraGov.Event.MembershipPromoted,
    AuroraGov.Event.MembershipDemoted,
    AuroraGov.Event.MembershipRevoked
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(%{ou_id: ou_id, person_id: person_id}) do
    ou = Helpers.non_empty(ou_id)
    person = Helpers.non_empty(person_id)
    entity_id = if ou && person, do: "#{ou}:#{person}", else: person || ou

    %{
      entity_type: "membership",
      entity_id: entity_id,
      ou_id: ou,
      person_id: person,
      refs: %{},
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 4. Poderes y Delegaciones
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.PowerUpdated,
    AuroraGov.Event.PowerDelegationActivated,
    AuroraGov.Event.PowerDelegationDeactivated
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(%{ou_id: ou_id, person_id: person_id, power_id: power_id}) do
    power = Helpers.non_empty(power_id)

    %{
      entity_type: "power",
      entity_id: power,
      ou_id: Helpers.non_empty(ou_id),
      person_id: Helpers.non_empty(person_id),
      refs: Helpers.compact_refs(%{"power_id" => power}),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 5. Propuestas y Votaciones
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.ProposalCreated do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    proposal_id = Helpers.non_empty(event.proposal_id)
    ou_start = Helpers.non_empty(event.proposal_ou_start_id)
    ou_end = Helpers.non_empty(event.proposal_ou_end_id)

    %{
      entity_type: "proposal",
      entity_id: proposal_id,
      ou_id: ou_end || ou_start,
      person_id: Helpers.non_empty(event.proposal_owner_id),
      refs:
        Helpers.compact_refs(%{
          "proposal_id" => proposal_id,
          "ou_start_id" => ou_start,
          "ou_end_id" => ou_end,
          "power_id" => Helpers.non_empty(event.proposal_power_id)
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.VoteEmited do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    proposal_id = Helpers.non_empty(event.proposal_id)

    %{
      entity_type: "proposal",
      entity_id: proposal_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: Helpers.non_empty(event.person_id),
      refs:
        Helpers.compact_refs(%{
          "proposal_id" => proposal_id,
          "vote_id" => Helpers.non_empty(event.vote_id)
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.ProposalExecuted do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    proposal_id = Helpers.non_empty(event.proposal_id)

    %{
      entity_type: "proposal",
      entity_id: proposal_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: Helpers.non_empty(event.person_id),
      refs:
        Helpers.compact_refs(%{
          "proposal_id" => proposal_id,
          "power_id" => Helpers.non_empty(event.proposal_power_id)
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.ProposalConsumed do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    proposal_id = Helpers.non_empty(event.proposal_id)

    %{
      entity_type: "proposal",
      entity_id: proposal_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: nil,
      refs: Helpers.compact_refs(%{"proposal_id" => proposal_id}),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 6. Roles
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.OURoleCreated,
    AuroraGov.Event.OURoleAssigned,
    AuroraGov.Event.OURoleUnassigned,
    AuroraGov.Event.OURoleArchived
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    role_id = Helpers.non_empty(event.role_id)

    %{
      entity_type: "role",
      entity_id: role_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: Helpers.non_empty(Map.get(event, :person_id)),
      refs: Helpers.compact_refs(%{"role_id" => role_id}),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 7. Proyectos
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.ProjectCreated,
    AuroraGov.Event.ProjectUpdated,
    AuroraGov.Event.ProjectArchived,
    AuroraGov.Event.ProjectTransferred
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    project_id = Helpers.non_empty(event.project_id)
    dest_ou = Helpers.non_empty(Map.get(event, :destination_ou_id))

    %{
      entity_type: "project",
      entity_id: project_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: nil,
      refs:
        Helpers.compact_refs(%{
          "project_id" => project_id,
          "destination_ou_id" => dest_ou
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 8. Tareas
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.TaskCreated,
    AuroraGov.Event.TaskUpdated,
    AuroraGov.Event.TaskAssigned,
    AuroraGov.Event.TaskCompleted,
    AuroraGov.Event.TaskAbandoned,
    AuroraGov.Event.TaskCancelled,
    AuroraGov.Event.TaskEvaluated
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    task_id = Helpers.non_empty(event.task_id)
    project_id = Helpers.non_empty(event.project_id)

    %{
      entity_type: "task",
      entity_id: task_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: Helpers.non_empty(Map.get(event, :person_id)),
      refs:
        Helpers.compact_refs(%{
          "task_id" => task_id,
          "project_id" => project_id
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 9. Recursos y Contabilidad (Ledger)
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.ResourceCreated,
    AuroraGov.Event.ResourceUpdated
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    resource_id = Helpers.non_empty(event.resource_id)

    %{
      entity_type: "resource",
      entity_id: resource_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: nil,
      refs: Helpers.compact_refs(%{"resource_id" => resource_id}),
      is_visible: true,
      redacted_fields: []
    }
  end
end

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.LedgerCreated do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    ledger_id = Helpers.non_empty(event.ledger_id)
    owner_id = Helpers.non_empty(event.owner_id)

    {ou_id, person_id} =
      case event.owner_type do
        type when type in [:ou, "ou"] -> {owner_id, nil}
        type when type in [:person, "person"] -> {nil, owner_id}
        _ -> {nil, nil}
      end

    %{
      entity_type: "ledger",
      entity_id: ledger_id,
      ou_id: ou_id,
      person_id: person_id,
      refs:
        Helpers.compact_refs(%{
          "ledger_id" => ledger_id,
          "resource_id" => Helpers.non_empty(event.resource_id),
          "owner_id" => owner_id
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

defimpl AuroraGov.Blockchain.EventMeta, for: AuroraGov.Event.TransactionRecorded do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    tx_id = Helpers.non_empty(event.transaction_id)
    ledger_ids = Helpers.extract_entry_field(event.entries, :ledger_id)
    resource_ids = Helpers.extract_entry_field(event.entries, :resource_id)

    %{
      entity_type: "transaction",
      entity_id: tx_id,
      ou_id: nil,
      person_id: nil,
      refs:
        Helpers.compact_refs(%{
          "ledger_ids" => ledger_ids,
          "resource_ids" => resource_ids,
          "reference_id" => Helpers.non_empty(event.reference_id)
        }),
      is_visible: true,
      redacted_fields: []
    }
  end
end

# =============================================================================
# 10. Acuerdos
# =============================================================================

defimpl AuroraGov.Blockchain.EventMeta,
  for: [
    AuroraGov.Event.AgreementEnacted,
    AuroraGov.Event.AgreementUpdated,
    AuroraGov.Event.AgreementRepealed
  ] do
  alias AuroraGov.Blockchain.EventMeta.Helpers

  def extract(event) do
    agreement_id = Helpers.non_empty(event.agreement_id)

    %{
      entity_type: "agreement",
      entity_id: agreement_id,
      ou_id: Helpers.non_empty(event.ou_id),
      person_id: nil,
      refs: Helpers.compact_refs(%{"agreement_id" => agreement_id}),
      is_visible: true,
      redacted_fields: []
    }
  end
end
