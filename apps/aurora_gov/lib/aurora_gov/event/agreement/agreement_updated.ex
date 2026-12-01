defmodule AuroraGov.Event.AgreementUpdated do
  @derive Jason.Encoder
  defstruct [:ou_id, :agreement_id, :title, :valid_from, :valid_until, :body, :version]
end
