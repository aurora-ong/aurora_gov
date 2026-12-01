defmodule AuroraGov.Event.AgreementRepealed do
  @derive Jason.Encoder
  defstruct [:ou_id, :agreement_id]
end
