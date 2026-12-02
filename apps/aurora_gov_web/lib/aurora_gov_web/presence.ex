defmodule AuroraGov.Web.Presence do
  use Phoenix.Presence,
    otp_app: :aurora_gov_web,
    pubsub_server: AuroraGov.PubSub

  @auth_sessions_topic "auth_sessions"

  def auth_sessions_topic, do: @auth_sessions_topic

  def online_auth_session_ids do
    @auth_sessions_topic
    |> list()
    |> Map.keys()
    |> MapSet.new()
  end
end
