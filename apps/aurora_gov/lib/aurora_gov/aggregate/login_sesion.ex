defmodule AuroraGov.Aggregate.LoginSession do
  alias AuroraGov.Aggregate.LoginSession
  alias AuroraGov.Event.UserLoggedIn

  defstruct [
    :session_id,
    :person_id,
    :logged_in_at
  ]

  def apply(
        _session,
        %UserLoggedIn{
          session_id: session_id,
          person_id: person_id,
          logged_in_at: logged_in_at
        }
      ) do
    %LoginSession{
      session_id: session_id,
      person_id: person_id,
      logged_in_at: logged_in_at
    }
  end
end
