defmodule AuroraGov.Event.AgreementEnacted do
  @derive Jason.Encoder
  defstruct [:ou_id, :agreement_id, :title, :valid_from, :valid_until, :body, :version]
end
