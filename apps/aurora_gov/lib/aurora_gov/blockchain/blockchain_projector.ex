defmodule AuroraGov.Blockchain.Projector do
  use Commanded.Projections.Ecto,
    application: AuroraGov,
    repo: AuroraGov.Projector.Repo,
    name: "aurora_gov-projector-blockchain",
    consistency: :strong

  require Logger
  import Ecto.Query

  alias AuroraGov.Blockchain.{EventMeta, Hasher}
  alias AuroraGov.Projector.Model.Block

  @genesis_hash String.duplicate("0", 64)

  project(%_struct{} = event, metadata, fn multi ->
    extracted = EventMeta.extract(event)
    redacted_fields = Map.get(extracted, :redacted_fields, [])

    sanitized_data =
      event
      |> Map.from_struct()
      |> Map.drop([:__meta__, :__struct__ | redacted_fields])

    ou_id = Map.get(extracted, :ou_id) || meta_string(metadata, "ou_id")
    person_id = Map.get(extracted, :person_id) || meta_string(metadata, "person_id")
    proposal_id_from_meta = meta_string(metadata, "proposal_id")

    refs =
      extracted
      |> Map.get(:refs, %{})
      |> maybe_put_ref("proposal_id", proposal_id_from_meta)

    clean_metadata = build_clean_metadata(metadata)
    payload_hash = Hasher.hash_event(sanitized_data)

    Ecto.Multi.run(multi, :chain_insert, fn repo, _changes ->
      last_entry = repo.one(from c in Block, order_by: [desc: c.index], limit: 1)
      {prev_hash, new_index} = get_chain_link(last_entry)

      current_hash = Hasher.chain_hash(payload_hash, prev_hash)

      entry = %Block{
        index: new_index,
        hash: current_hash,
        prev_hash: prev_hash,
        event_id: metadata.event_id,
        event_type: Atom.to_string(event.__struct__),
        occurred_at: metadata.created_at,
        correlation_id: metadata.correlation_id,
        causation_id: metadata.causation_id,
        is_visible: Map.get(extracted, :is_visible, true),
        ou_id: ou_id,
        person_id: person_id,
        entity_type: Map.get(extracted, :entity_type),
        entity_id: Map.get(extracted, :entity_id),
        refs: refs,
        metadata: clean_metadata,
        data: sanitized_data
      }

      repo.insert(entry)
    end)
  end)

  defp get_chain_link(nil), do: {@genesis_hash, 1}
  defp get_chain_link(entry), do: {entry.hash, entry.index + 1}

  defp meta_string(metadata, key) when is_map(metadata) do
    val = Map.get(metadata, key) || Map.get(metadata, String.to_atom(key))
    if is_binary(val) and val != "", do: val, else: nil
  end

  defp meta_string(_, _), do: nil

  defp maybe_put_ref(refs, _key, nil), do: refs
  defp maybe_put_ref(refs, _key, ""), do: refs
  defp maybe_put_ref(refs, key, val), do: Map.put_new(refs, key, val)

  defp build_clean_metadata(metadata) when is_map(metadata) do
    %{
      "proposal_id" => meta_string(metadata, "proposal_id"),
      "person_id" => meta_string(metadata, "person_id"),
      "ou_id" => meta_string(metadata, "ou_id"),
      "stream_id" => meta_string(metadata, "stream_id"),
      "stream_version" => Map.get(metadata, :stream_version)
    }
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end

  defp build_clean_metadata(_), do: %{}
end
