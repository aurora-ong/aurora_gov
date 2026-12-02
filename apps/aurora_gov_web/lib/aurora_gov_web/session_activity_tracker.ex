defmodule AuroraGov.Web.SessionActivityTracker do
  use GenServer

  require Logger

  alias AuroraGov.Context.PersonContext
  alias AuroraGov.Web.Presence

  @refresh_interval :timer.minutes(5)

  def start_link(_opts) do
    GenServer.start_link(
      __MODULE__,
      %{},
      name: __MODULE__
    )
  end

  def refresh_now do
    GenServer.call(__MODULE__, :refresh_now)
  end

  @impl true
  def init(state) do
    schedule_refresh()

    {:ok, state}
  end

  @impl true
  def handle_info(:refresh_activity, state) do
    refresh_sessions()
    schedule_refresh()

    {:noreply, state}
  end

  @impl true
  def handle_call(:refresh_now, _from, state) do
    result = refresh_sessions()

    {:reply, result, state}
  end

  defp refresh_sessions do
    session_ids =
      Presence.online_auth_session_ids()
      |> MapSet.to_list()

    case PersonContext.touch_active_sessions(session_ids) do
      {:ok, count} = result ->
        Logger.debug(
          "Actividad actualizada para #{count} sesiones."
        )

        result

      error ->
        Logger.warning(
          "No se pudo actualizar la actividad de sesiones: #{inspect(error)}"
        )

        error
    end
  end

  defp schedule_refresh do
    Process.send_after(
      self(),
      :refresh_activity,
      @refresh_interval
    )
  end
end
