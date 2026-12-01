defmodule AuroraGov.CommandHandler.AgreementHandler do
  @behaviour Commanded.Commands.Handler

  alias AuroraGov.Aggregate.OU
  alias AuroraGov.Command.{EnactAgreement, UpdateAgreement, RepealAgreement}
  alias AuroraGov.Event.{AgreementEnacted, AgreementUpdated, AgreementRepealed}

  def handle(%OU{ou_id: nil}, _command) do
    {:error, :ou_not_exists}
  end

  def handle(%OU{ou_status: :archived}, _command) do
    {:error, :ou_archived}
  end

  def handle(%OU{} = ou, %EnactAgreement{} = cmd) do
    agreements = ou.ou_agreements || %{}

    cond do
      Map.has_key?(agreements, cmd.agreement_id) ->
        {:error, :agreement_already_exists}

      invalid_date_range?(cmd.valid_from, cmd.valid_until) ->
        {:error, :invalid_date_range}

      true ->
        %AgreementEnacted{
          ou_id: cmd.ou_id,
          agreement_id: cmd.agreement_id,
          title: cmd.title,
          valid_from: cmd.valid_from,
          valid_until: cmd.valid_until,
          body: cmd.body,
          version: 1
        }
    end
  end

  def handle(%OU{} = ou, %UpdateAgreement{} = cmd) do
    agreements = ou.ou_agreements || %{}

    case Map.get(agreements, cmd.agreement_id) do
      nil ->
        {:error, :agreement_not_found}

      %{status: :repealed} ->
        {:error, :agreement_repealed}

      agreement ->
        if invalid_date_range?(cmd.valid_from, cmd.valid_until) do
          {:error, :invalid_date_range}
        else
          %AgreementUpdated{
            ou_id: cmd.ou_id,
            agreement_id: cmd.agreement_id,
            title: cmd.title,
            valid_from: cmd.valid_from,
            valid_until: cmd.valid_until,
            body: cmd.body,
            version: (Map.get(agreement, :version) || 1) + 1
          }
        end
    end
  end

  def handle(%OU{} = ou, %RepealAgreement{} = cmd) do
    agreements = ou.ou_agreements || %{}

    case Map.get(agreements, cmd.agreement_id) do
      nil ->
        {:error, :agreement_not_found}

      %{status: :repealed} ->
        {:error, :agreement_already_repealed}

      _agreement ->
        %AgreementRepealed{
          ou_id: cmd.ou_id,
          agreement_id: cmd.agreement_id
        }
    end
  end

  defp invalid_date_range?(%Date{} = from, %Date{} = until) do
    Date.compare(until, from) == :lt
  end

  defp invalid_date_range?(_, _), do: false
end
