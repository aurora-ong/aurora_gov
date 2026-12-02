defmodule AuroraGov.Web.Auth do
  use AuroraGov.Web, :verified_routes

  import Plug.Conn
  import Phoenix.Controller

  alias AuroraGov.Context.PersonContext

  # Keep the remember me cookie aligned with the
  # maximum server-side session validity.
  @max_age 60 * 60 * 24 * 7
  @remember_me_cookie "_aurora_gov_web_auth_remember_me"
  @remember_me_options [sign: true, max_age: @max_age, same_site: "Lax"]

  @doc """
  Logs the person in.

  It renews the session ID and clears the whole session
  to avoid fixation attacks. See the renew_session
  function to customize this behaviour.

  It also sets a `:live_socket_id` key in the session,
  so LiveView sessions are identified and automatically
  disconnected on log out. The line can be safely removed
  if you are not using LiveView.
  """
  def log_in_person(conn, person, params \\ %{}) do
    metadata = session_metadata(conn)
    token = PersonContext.generate_person_session_token(person, metadata)
    person_return_to = get_session(conn, :person_return_to)

    conn
    |> renew_session()
    |> put_token_in_session(token)
    |> maybe_write_remember_me_cookie(token, params)
    |> redirect(to: person_return_to || signed_in_path(conn))
  end

  defp session_metadata(conn) do
    %{
      browser: Browser.name(conn),
      browser_version: Browser.full_version(conn),
      platform: normalize_browser_value(Browser.platform(conn)),
      operating_system: Browser.full_platform_name(conn),
      device_type: normalize_browser_value(Browser.device_type(conn)),
      known_browser: Browser.known?(conn),
      bot: Browser.bot?(conn)
    }
  end

  defp normalize_browser_value(value) when is_atom(value) do
  Atom.to_string(value)
  end

  defp normalize_browser_value(value), do: value

  defp maybe_write_remember_me_cookie(conn, token, %{"remember_me" => "true"}) do
    put_resp_cookie(conn, @remember_me_cookie, token, @remember_me_options)
  end

  defp maybe_write_remember_me_cookie(conn, _token, _params) do
    conn
  end

  # This function renews the session ID and erases the whole
  # session to avoid fixation attacks. If there is any data
  # in the session you may want to preserve after log in/log out,
  # you must explicitly fetch the session data before clearing
  # and then immediately set it after clearing, for example:
  #
  #     defp renew_session(conn) do
  #       preferred_locale = get_session(conn, :preferred_locale)
  #
  #       conn
  #       |> configure_session(renew: true)
  #       |> clear_session()
  #       |> put_session(:preferred_locale, preferred_locale)
  #     end
  #
  defp renew_session(conn) do
    delete_csrf_token()

    conn
    |> configure_session(renew: true)
    |> clear_session()
  end

  @doc """
  Logs the person out.

  It clears all session data for safety. See renew_session.
  """
  def log_out_person(conn) do
    person_token = get_session(conn, :person_token)
    person_token && PersonContext.delete_person_session_token(person_token)

    if live_socket_id = get_session(conn, :live_socket_id) do
      AuroraGov.Web.Endpoint.broadcast(live_socket_id, "disconnect", %{})
    end

    conn
    |> renew_session()
    |> delete_resp_cookie(@remember_me_cookie)
    |> redirect(to: ~p"/")
  end

  @doc """
  Authenticates the person by looking into the session
  and remember me token.
  """
  def fetch_current_person(conn, _opts) do
    {person_token, conn} = ensure_person_token(conn)
    person = person_token && PersonContext.get_person_by_session_token(person_token)
    assign(conn, :current_person, person)
  end

  defp ensure_person_token(conn) do
    if token = get_session(conn, :person_token) do
      {token, conn}
    else
      conn = fetch_cookies(conn, signed: [@remember_me_cookie])

      if token = conn.cookies[@remember_me_cookie] do
        {token, put_token_in_session(conn, token)}
      else
        {nil, conn}
      end
    end
  end

  @doc """
  Handles mounting and authenticating the current_person in LiveViews.

  ## `on_mount` arguments

    * `:mount_current_person` - Assigns current_person
      to socket assigns based on person_token, or nil if
      there's no person_token or no matching person.

    * `:ensure_authenticated` - Authenticates the person from the session,
      and assigns the current_person to socket assigns based
      on person_token.
      Redirects to login page if there's no logged person.

    * `:redirect_if_person_is_authenticated` - Authenticates the person from the session.
      Redirects to signed_in_path if there's a logged person.

  ## Examples

  Use the `on_mount` lifecycle macro in LiveViews to mount or authenticate
  the current_person:

      defmodule AuroraGov.Web.PageLive do
        use AuroraGov.Web, :live_view

        on_mount {AuroraGov.Web.PersonAuth, :mount_current_person}
        ...
      end

  Or use the `live_session` of your router to invoke the on_mount callback:

      live_session :authenticated, on_mount: [{AuroraGov.Web.PersonAuth, :ensure_authenticated}] do
        live "/profile", ProfileLive, :index
      end
  """
  def on_mount(:mount_current_person, _params, session, socket) do
      socket =
        socket
        |> mount_current_person(session)
        |> track_current_session()

      {:cont, socket}
  end

  def on_mount(:ensure_authenticated, _params, session, socket) do
    socket = mount_current_person(socket, session)

    if socket.assigns.current_person do
      socket = track_current_session(socket)
      {:cont, socket}
    else
      socket =
        socket
        |> Phoenix.LiveView.put_flash(:error, "Debes iniciar sesión para acceder a esta página.")
        |> Phoenix.LiveView.redirect(to: ~p"/persons/log_in")

      {:halt, socket}
    end
  end

  defp track_current_session(socket) do
    if Phoenix.LiveView.connected?(socket) do
      case {
        socket.assigns[:current_session_id],
        socket.assigns[:current_person]
      } do
        {session_id, person}
        when is_binary(session_id) and not is_nil(person) ->
          AuroraGov.Web.Presence.track(
            self(),
            AuroraGov.Web.Presence.auth_sessions_topic(),
            session_id,
            %{
              person_id: person.person_id,
              connected_at: System.system_time(:second)
            }
          )

        _ ->
          :ok
      end
    end

    socket
  end

  def on_mount(:redirect_if_person_is_authenticated, _params, session, socket) do
    socket = mount_current_person(socket, session)

    if socket.assigns.current_person do
      {:halt, Phoenix.LiveView.redirect(socket, to: signed_in_path(socket))}
    else
      {:cont, socket}
    end
  end

  defp mount_current_person(socket, session) do
      case session["person_token"] do
    nil ->
      socket
      |> Phoenix.Component.assign(:current_person, nil)
      |> Phoenix.Component.assign(:current_session_id, nil)

    person_token ->
      case PersonContext.get_person_and_session_by_session_token(person_token) do
        {person, auth_session} ->
          socket
          |> Phoenix.Component.assign(:current_person, person)
          |> Phoenix.Component.assign(:current_session_id, auth_session.session_id)

        nil ->
          socket
          |> Phoenix.Component.assign(:current_person, nil)
          |> Phoenix.Component.assign(:current_session_id, nil)
      end
    end
  end

  @doc """
  Used for routes that require the person to not be authenticated.
  """
  def redirect_if_person_is_authenticated(conn, _opts) do
    if conn.assigns[:current_person] do
      conn
      |> redirect(to: signed_in_path(conn))
      |> halt()
    else
      conn
    end
  end

  @doc """
  Used for routes that require the person to be authenticated.

  If you want to enforce the person email is confirmed before
  they use the application at all, here would be a good place.
  """
  def require_authenticated_person(conn, _opts) do
    if conn.assigns[:current_person] do
      conn
    else
      conn
      |> put_flash(:error, "Debes iniciar sesión para acceder a esta página.")
      |> maybe_store_return_to()
      |> redirect(to: ~p"/persons/log_in")
      |> halt()
    end
  end

  defp put_token_in_session(conn, token) do
    conn
    |> put_session(:person_token, token)
    |> put_session(:live_socket_id, "persons_sessions:#{Base.url_encode64(token)}")
  end

  defp maybe_store_return_to(%{method: "GET"} = conn) do
    put_session(conn, :person_return_to, current_path(conn))
  end

  defp maybe_store_return_to(conn), do: conn

  defp signed_in_path(_conn), do: ~p"/app/"
end
