defmodule AuroraGov.Event.ProposalExecuted do
  @derive Jason.Encoder
  defstruct [
    :proposal_id,
    :ou_id,
    :person_id,
    :proposal_power_id,
    :proposal_power_data
  ]
end
