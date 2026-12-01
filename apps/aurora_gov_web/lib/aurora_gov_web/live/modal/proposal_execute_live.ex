defmodule AuroraGov.Web.Live.Proposal.ExecuteModal do
  use AuroraGov.Web, :live_component
  alias Phoenix.LiveView.AsyncResult
  require Logger

  defmodule Context do
    defstruct proposal_id: nil, can_execute?: nil
  end

  @impl true
  def mount(socket) do
    socket =
      socket
      |> assign(:context, AsyncResult.loading())

    {:ok, socket}
  end

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(:id, assigns.id)
      |> assign(:app_context, assigns.app_context)
      |> start_async(:load_data, fn ->
        load_data(assigns.proposal_id, assigns.app_context.current_person.person_id)
      end)

    {:ok, socket}
  end

  defp load_data(proposal_id, person_id) do
    Logger.debug("Cargando ExecuteModal #{proposal_id}, #{person_id}")

    %Context{
      proposal_id: proposal_id,
      can_execute?: AuroraGov.Context.ProposalContext.can_proposal_execute?(proposal_id)
    }
  end

  @impl true
  def handle_async(
        :load_data,
        {:ok, result},
        socket
      ) do
    Logger.debug("Cargando ExecuteModal handle_async #{inspect(result)}")

    case result do
      %Context{} = context ->
        socket =
          socket
          |> assign(:context, AsyncResult.ok(context))

        {:noreply, socket}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:context, AsyncResult.failed(socket.assigns.context, reason))
         |> put_flash(:error, "Error cargando")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id}>
      <.modal
        id={"modal-#{@id}"}
        show
        title="Promulgar"
        title_icon="fa-solid fa-bullhorn"
        size="medium"
        on_cancel={JS.push("app_modal_close", value: %{modal: @id})}
      >
        <div class="mx-auto my-auto w-max-lg flex flex-col justify-center items-start">
          <.async_result :let={context} assign={@context}>
            <:loading><.loading_spinner size="double_large" text="Validando" /></:loading>

            <:failed :let={error}>
              <div class="text-center py-8 flex-1 flex flex-col justify-center items-center">
                <i class="fa-solid fa-exclamation-triangle text-4xl text-gray-300 mb-4"></i>
                <h3 class="text-lg font-medium text-gray-900 mb-2">Error al cargar</h3>

                <p class="text-gray-500">No se pudo cargar. <br /> {inspect(error)}</p>
              </div>
            </:failed>

            <h4 :if={context.can_execute?} class="mb-5">
              Hacer click en promulgar hará esta acción oficial y será notificada publicamente. Esta acción no se puede cancelar.
            </h4>

            <h4 :if={!context.can_execute?} class="mb-5">
              Esta propuesta aún no reune los votos necesarios para ser promulgada.
            </h4>

            <.button
              phx-click="submit"
              phx-target={@myself}
              phx-disable-with="..."
              class="w-full primary filled"
              disabled={!context.can_execute?}
            >
              Promulgar
            </.button>
          </.async_result>
        </div>
      </.modal>
    </div>
    """
  end

  @impl true
  def handle_event("submit", _params, socket) do
    socket =
      case AuroraGov.Context.ProposalContext.consume_proposal!(
             socket.assigns.context.result.proposal_id,
             socket.assigns.app_context.current_person.person_id
           ) do
        {:ok, _result} ->
          send(self(), {:close, :app_modal, "proposal_vote_update_modal"})

          socket
          |> put_flash(:success, "Promulgado")

        {:error, reason} ->
          send(self(), {:close, :app_modal, "proposal_vote_update_modal"})

          socket
          |> put_flash(:info, "No se pudo ejecutar #{reason}")
      end

    {:noreply, socket}
  end
end
