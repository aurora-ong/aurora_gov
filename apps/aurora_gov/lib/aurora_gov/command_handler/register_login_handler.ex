defmodule AuroraGov.CommandHandler.RegisterLoginHandler do
  @behaviour Commanded.Commands.Handler

  alias AuroraGov.Aggregate.LoginSession
  alias AuroraGov.Command.RegisterLogin
  alias AuroraGov.Event.UserLoggedIn

  def handle(
        %LoginSession{session_id: nil},
        %RegisterLogin{
          session_id: session_id,
          person_id: person_id,
          browser: browser,
          browser_version: browser_version,
          platform: platform,
          operating_system: operating_system,
          device_type: device_type,
          known_browser: known_browser,
          bot: bot,
          logged_in_at: logged_in_at
        }
      ) do
    %UserLoggedIn{
      session_id: session_id,
      person_id: person_id,
      browser: browser,
      browser_version: browser_version,
      platform: platform,
      operating_system: operating_system,
      device_type: device_type,
      known_browser: known_browser,
      bot: bot,
      logged_in_at: logged_in_at
    }
  end

  def handle(
        %LoginSession{},
        %RegisterLogin{}
      ) do
    {:error, :login_already_registered}
  end
end
