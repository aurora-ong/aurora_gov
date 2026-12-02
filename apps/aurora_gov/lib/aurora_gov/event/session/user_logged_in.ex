defmodule AuroraGov.Event.UserLoggedIn do
  @derive Jason.Encoder

  defstruct [
    :session_id,
    :person_id,
    :browser,
    :browser_version,
    :platform,
    :operating_system,
    :device_type,
    :known_browser,
    :bot,
    :logged_in_at
  ]
end
