defmodule AuroraGov.Projector.AgreementProjector do
  import Ecto.Query

  alias AuroraGov.Projector.Model.Agreement
  alias AuroraGov.Event.{AgreementEnacted, AgreementUpdated, AgreementRepealed}

  def project(%AgreementEnacted{} = event, metadata, multi) do
    params = %{
      agreement_id: event.agreement_id,
      ou_id: event.ou_id,
      title: event.title,
      valid_from: parse_date(event.valid_from),
      valid_until: parse_date(event.valid_until),
      body: event.body,
      status: :active,
      version: event.version || 1,
      created_at: metadata.created_at,
      updated_at: metadata.created_at
    }

    changeset = Agreement.changeset(%Agreement{}, params)

    multi
    |> Ecto.Multi.insert(:agreement_insert, changeset)
    |> Ecto.Multi.run(:projector_update, fn _repo, %{agreement_insert: agreement} ->
      {:ok, {:agreement_enacted, agreement}}
    end)
  end

  def project(%AgreementUpdated{} = event, metadata, multi) do
    query = from(a in Agreement, where: a.agreement_id == ^event.agreement_id)

    multi
    |> Ecto.Multi.update_all(:agreement_update, query,
      set: [
        title: event.title,
        valid_from: parse_date(event.valid_from),
        valid_until: parse_date(event.valid_until),
        body: event.body,
        version: event.version,
        updated_at: metadata.created_at
      ]
    )
    |> Ecto.Multi.run(:projector_update, fn _repo, _changes ->
      {:ok,
       {:agreement_updated,
        %{
          agreement_id: event.agreement_id,
          ou_id: event.ou_id,
          title: event.title,
          version: event.version
        }}}
    end)
  end

  def project(%AgreementRepealed{} = event, metadata, multi) do
    query = from(a in Agreement, where: a.agreement_id == ^event.agreement_id)

    multi
    |> Ecto.Multi.update_all(:agreement_repeal, query,
      set: [
        status: :repealed,
        repealed_at: metadata.created_at,
        updated_at: metadata.created_at
      ]
    )
    |> Ecto.Multi.run(:projector_update, fn _repo, _changes ->
      {:ok,
       {:agreement_repealed,
        %{
          agreement_id: event.agreement_id,
          ou_id: event.ou_id
        }}}
    end)
  end

  defp parse_date(nil), do: nil
  defp parse_date(%Date{} = date), do: date

  defp parse_date(str) when is_binary(str) do
    case Date.from_iso8601(str) do
      {:ok, date} -> date
      _ -> nil
    end
  end
end
