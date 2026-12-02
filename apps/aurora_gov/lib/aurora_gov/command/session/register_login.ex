defmodule AuroraGov.Command.RegisterLogin do
  use Commanded.Command,
    session_id: :string,
    person_id: :string,
    browser: :string,
    browser_version: :string,
    platform: :string,
    operating_system: :string,
    device_type: :string,
    known_browser: :boolean,
    bot: :boolean,
    logged_in_at: :utc_datetime_usec

  def handle_validate(changeset) do
    changeset
    |> validate_required([
      :session_id,
      :person_id,
      :logged_in_at
    ])
  end
end
