defmodule AuroraGov.Context.PersonContext do
  @moduledoc """
  The Persons context.
  """

  import Ecto.Query, warn: false
  alias AuroraGov.Auth
  alias AuroraGov.Projector.Repo
  alias AuroraGov.Projector.Model.Person

  alias AuroraGov.Auth.AuthToken
  alias AuroraGov.Command.RegisterLogin

  @session_status_logged_out "logged_out"

  def register_person(person_params) do
    changeset = AuroraGov.Command.RegisterPerson.new(person_params)

    case Ecto.Changeset.apply_action(changeset, :register) do
      {:ok, command} ->
        case AuroraGov.dispatch(command, consistency: :eventual, returning: :aggregate_state) do
          {:ok, %{person_id: person_id}} ->
            {:ok, person_id}

          {:error, :person_already_exists} ->
            error_changeset =
              Ecto.Changeset.add_error(
                changeset,
                :person_id,
                "ya existe una cuenta con este id"
              )

            {:error, error_changeset}

          {:error, reason} ->
            {:error,
             Ecto.Changeset.add_error(
               changeset,
               :person_id,
               "Error inesperado: #{inspect(reason)}"
             )}
        end

      {:error, invalid_changeset} ->
        {:error, invalid_changeset}
    end
  end

  def register_person!(person_params) do
    changeset = AuroraGov.Command.RegisterPerson.new(person_params)

    case Ecto.Changeset.apply_action(changeset, :register) do
      {:ok, command} ->
        case AuroraGov.dispatch(command, consistency: :strong, returning: :aggregate_state) do
          {:ok, %{person_id: person_id}} ->
            {:ok, person_id}

          {:error, :person_already_exists} ->
            changeset =
              Ecto.Changeset.add_error(
                changeset,
                :person_id,
                "ya existe una cuenta con este id"
              )

            {:error, changeset}

          {:error, reason} ->
            {:error,
             Ecto.Changeset.add_error(
               changeset,
               :person_id,
               "Error inesperado: #{inspect(reason)}"
             )}
        end

      {:error, invalid_changeset} ->
        {:error, invalid_changeset}
    end
  end

  ## Database getters

  @doc """
  Gets a person by email.

  ## Examples

      iex> get_person_by_email("foo@example.com")
      %Person{}

      iex> get_person_by_email("unknown@example.com")
      nil

  """
  def get_person_by_email(email) when is_binary(email) do
    Repo.get_by(Person, email: email)
  end

  @doc """
  Gets a person by email and password.

  ## Examples

      iex> get_person_by_email_and_password("foo@example.com", "correct_password")
      %Person{}

      iex> get_person_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_person_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    person = Repo.get_by(Person, person_mail: email)
    if Auth.valid_password?(person, password), do: person
  end

  @doc """
  Gets a person by id and password.

  ## Examples

      iex> get_person_by_email_and_password("foo@example.com", "correct_password")
      %Person{}

      iex> get_person_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_person_by_id_and_password(id, password)
      when is_binary(id) and is_binary(password) do
    person = Repo.get_by(Person, person_id: id)
    if Auth.valid_password?(person, password), do: person
  end

  @doc """
  Gets a single person.

  Raises `Ecto.NoResultsError` if the Person does not exist.

  ## Examples

      iex> get_person!(123)
      %Person{}

      iex> get_person!(456)
      ** (Ecto.NoResultsError)

  """
  def get_person!(id), do: Repo.get!(Person, id)

  @doc """
  Gets a single person.
  Returns nil if the Person does not exist.
  """
  def get_person(id), do: Repo.get(Person, id)

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_person_session_token(person) do
    generate_person_session_token(person, %{})
  end

  def generate_person_session_token(person, metadata) when is_map(metadata) do
    {token, person_token} =
      AuthToken.build_session_token(person, metadata)

    Repo.insert!(person_token)

    register_login_event!(person_token)

    token
  end

  defp register_login_event!(person_token) do
    changeset =
      RegisterLogin.new(
        session_id: person_token.session_id,
        person_id: person_token.person_id,
        browser: person_token.browser,
        browser_version: person_token.browser_version,
        platform: person_token.platform,
        operating_system: person_token.operating_system,
        device_type: person_token.device_type,
        known_browser: person_token.known_browser,
        bot: person_token.bot,
        logged_in_at: person_token.last_seen_at
      )

      command =
        Ecto.Changeset.apply_changes(changeset)

    case AuroraGov.dispatch(command) do
      :ok ->
        :ok

      {:error, reason} ->
        raise "No se pudo registrar el evento login: #{inspect(reason)}"
    end
  end

  @doc """
  Gets the person with the given signed token.
  """
  def get_person_by_session_token(token) do
    {:ok, query} = AuthToken.verify_session_token_query(token)
    Repo.one(query)
  end



  def get_person_and_session_by_session_token(token) do
    case get_person_by_session_token(token) do
      nil ->
        nil

      person ->
        auth_session =
          token
          |> AuthToken.by_token_and_context_query("session")
          |> Repo.one()

        case auth_session do
          %AuthToken{} -> {person, auth_session}
          nil -> nil
        end
    end
  end

  @doc """
  Closes the session associated with the given token while preserving
  its audit record.
  """


  def delete_person_session_token(token) do
    now =
      DateTime.utc_now()
      |> DateTime.truncate(:microsecond)

    token
    |> AuthToken.by_token_and_context_query("session")
    |> Repo.update_all(
      set: [
        status: @session_status_logged_out,
        ended_at: now,
        last_seen_at: now
      ]
    )

    :ok
  end

  @doc"""
    Active sessions list
  """
  def touch_active_sessions([]), do: {:ok, 0}

  def touch_active_sessions(session_ids) when is_list(session_ids) do
    now =
      DateTime.utc_now()
      |> DateTime.truncate(:microsecond)

    {updated_count, _} =
      AuthToken
      |> where(
        [token],
        token.context == "session" and
          token.session_id in ^session_ids and
          token.status == "active" and
          is_nil(token.ended_at) and
          token.expires_at > ^now
      )
      |> Repo.update_all(
        set: [
          last_seen_at: now
        ]
      )

    {:ok, updated_count}
  end

  def latest_session_activity_by_person_ids([]), do: %{}

  def latest_session_activity_by_person_ids(person_ids) when is_list(person_ids) do
    AuthToken
    |> where(
      [token],
      token.context == "session" and
        token.person_id in ^person_ids and
        not is_nil(token.last_seen_at)
    )
    |> group_by([token], token.person_id)
    |> select([token], {token.person_id, max(token.last_seen_at)})
    |> Repo.all()
    |> Map.new()
  end

  
  ## Confirmation

  @doc ~S"""
  Delivers the confirmation email instructions to the given person.

  ## Examples
      iex>  deliver_person_confirmation_instructions(person, &url(~p"/persons/confirm/#{&1}"))
      {:ok, %{to: ..., body: ...}}

      iex> deliver_person_confirmation_instructions(confirmed_person, &url(~p"/persons/confirm/#{&1}"))
      {:error, :already_confirmed}

  """
  def deliver_person_confirmation_instructions(
        %Person{} = _person,
        confirmation_url_fun
      )
      when is_function(confirmation_url_fun, 1) do
    # if person.confirmed_at do
    #   {:error, :already_confirmed}
    # else
    #   {encoded_token, person_token} = AuthToken.build_email_token(person, "confirm")
    #   Repo.insert!(person_token)

    #   PersonNotifier.deliver_confirmation_instructions(
    #     person,
    #     confirmation_url_fun.(encoded_token)
    #   )
    # end
  end
end
