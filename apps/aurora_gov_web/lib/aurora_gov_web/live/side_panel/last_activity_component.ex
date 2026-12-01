defmodule AuroraGov.Web.Live.Panel.Side.LastActivity do
  use AuroraGov.Web, :live_component
  alias Phoenix.LiveView.AsyncResult
  alias AuroraGov.Context.BlockchainContext
  alias AuroraGov.Web.Utils.ActivityPresenter
  require Logger

  defmodule Context do
    defstruct activity_list: [], page: 1, has_more: true, loading_more: false
  end

  @impl true
  def mount(socket) do
    socket =
      socket
      |> assign(:scope, "all")
      |> assign(:context, AsyncResult.loading())

    {:ok, socket}
  end

  @impl true
  def update(assigns, socket) do
    ou_id = assigns.app_context.current_ou_id
    current_person = assigns.app_context.current_person
    person_id = if current_person, do: current_person.person_id, else: nil

    scope =
      case socket.assigns[:scope] || "all" do
        "me" when is_nil(person_id) -> "all"
        other -> other
      end

    socket =
      socket
      |> assign(assigns)
      |> assign(:ou_id, ou_id)
      |> assign(:current_person, current_person)
      |> assign(:scope, scope)
      |> assign(:context, AsyncResult.loading())
      |> start_async(:load_initial, fn -> load_page(ou_id, 1, scope, person_id) end)

    {:ok, socket}
  end

  @impl true
  def handle_event("update_filter", %{"filter" => "me"}, %{assigns: %{current_person: nil}} = socket) do
    {:noreply, socket}
  end

  def handle_event("update_filter", %{"filter" => scope}, socket)
      when scope in ["all", "ou", "me"] do
    ou_id = socket.assigns.ou_id
    person_id = if socket.assigns.current_person, do: socket.assigns.current_person.person_id, else: nil

    socket =
      socket
      |> assign(:scope, scope)
      |> assign(:context, AsyncResult.loading())
      |> start_async(:load_initial, fn -> load_page(ou_id, 1, scope, person_id) end)

    {:noreply, socket}
  end

  @impl true
  def handle_event("load_more", _params, socket) do
    case socket.assigns.context do
      %AsyncResult{
        result: %Context{loading_more: false, has_more: true, page: current_page} = ctx
      } ->
        socket = assign(socket, :context, AsyncResult.ok(%{ctx | loading_more: true}))

        ou_id = socket.assigns.ou_id
        scope = socket.assigns.scope
        person_id = if socket.assigns.current_person, do: socket.assigns.current_person.person_id, else: nil

        {:noreply,
         start_async(socket, :load_more_async, fn ->
           load_page(ou_id, current_page + 1, scope, person_id)
         end)}

      _ ->
        {:noreply, socket}
    end
  end

  defp load_page(ou_id, page, scope, person_id) do
    opts =
      case scope do
        "ou" -> [scope: :ou]
        "me" -> [scope: :all, person_id: person_id]
        _ -> [scope: :all]
      end

    params = %{page: page, page_size: 10, order_by: [:index], order_directions: [:desc]}

    case BlockchainContext.list_timeline(ou_id, params, opts) do
      {:ok, {blocks, meta}} ->
        has_more = meta.next_page != nil
        {blocks, page, has_more}

      {:error, reason} ->
        Logger.error("Error cargando timeline pg #{page}: #{inspect(reason)}")
        {[], page, false}
    end
  end

  @impl true
  def handle_async(:load_initial, {:ok, {blocks, page, has_more}}, socket) do
    ctx = %Context{
      activity_list: blocks,
      page: page,
      has_more: has_more,
      loading_more: false
    }

    {:noreply, assign(socket, :context, AsyncResult.ok(ctx))}
  end

  @impl true
  def handle_async(:load_more_async, {:ok, {new_blocks, new_page, has_more}}, socket) do
    current_ctx = socket.assigns.context.result

    updated_ctx = %{
      current_ctx
      | activity_list: current_ctx.activity_list ++ new_blocks,
        page: new_page,
        has_more: has_more,
        loading_more: false
    }

    {:noreply, assign(socket, :context, AsyncResult.ok(updated_ctx))}
  end

  @impl true
  def handle_async(_name, {:exit, reason}, socket) do
    {:noreply, assign(socket, :context, AsyncResult.failed(socket.assigns.context, reason))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id} class="h-full">
      <AuroraGov.Web.CoreComponents.side_panel_layout
        title="Última actividad"
        icon="fa-solid fa-clock-rotate-left"
        on_close="toggle_activity_panel"
      >
        <div class="mb-3">
          <.filter_button_group
            size="sm"
            options={[
              %{label: "Todo", value: "all"},
              %{label: "Esta unidad", value: "ou"},
              %{
                label: "Mis eventos",
                value: "me",
                disabled: is_nil(@current_person),
                title: if(is_nil(@current_person), do: "Inicia sesión para ver tus eventos")
              }
            ]}
            selected={@scope}
            on_select="update_filter"
            phx_target={@myself}
          />
        </div>

        <.async_result :let={context} assign={@context}>
          <:loading>
            <div class="flex justify-center p-8"><.loading_spinner size="double_large" /></div>
          </:loading>

          <:failed :let={_error}>
            <div class="text-center py-8 flex-1 flex flex-col justify-center items-center">
              <i class="fa-solid fa-exclamation-triangle text-4xl text-gray-300 mb-4"></i>
              <h3 class="text-lg font-medium text-gray-900 mb-2">No se pudo cargar</h3>

              <p class="text-gray-500 text-xs truncate max-w-xs">
                Cierra y vuelve a abrir el panel para reintentar.
              </p>
            </div>
          </:failed>

          <div id="activity-scroll-container" class="flex flex-col gap-3 pr-1">
            <%= if Enum.empty?(context.activity_list) do %>
              <div class="text-gray-500 text-sm italic p-4 text-center border border-dashed rounded-lg bg-gray-50">
                <%= case @scope do %>
                  <% "ou" -> %>
                    No hay actividad reciente en esta unidad.
                  <% "me" -> %>
                    No tienes eventos registrados todavía.
                  <% _ -> %>
                    No hay actividad registrada todavía.
                <% end %>
              </div>
            <% else %>
              <%= for block <- context.activity_list do %>
                <% item = ActivityPresenter.present(block, @ou_id) %>
                <div
                  id={"block-#{block.index}"}
                  class="bg-white rounded-lg shadow-sm border border-gray-200 transition hover:shadow-md hover:border-aurora_blue_light/40 relative group overflow-hidden"
                >
                  <div class={["absolute left-0 top-0 bottom-0 w-1", item.accent_class]}></div>

                  <.activity_link to={item.link}>
                    <div class="p-3 pl-3.5 flex items-start justify-between gap-2.5">
                      <div class={[
                        "w-7 h-7 rounded-lg flex items-center justify-center shrink-0 mt-0.5 text-xs",
                        item.icon_class
                      ]}>
                        <i class={item.icon}></i>
                      </div>

                      <div class="flex-1 min-w-0">
                        <div class="flex flex-wrap items-center gap-1.5 mb-1">
                          <span class="text-[11px] font-semibold text-gray-700">
                            {item.label}
                          </span>
                          <span class="text-[11px] text-gray-400 font-mono">
                            · {format_date(block.occurred_at)}
                          </span>
                          <span
                            :if={@scope != "ou" && item.ou_name}
                            class="text-[10px] px-1.5 py-0.5 rounded bg-gray-100 text-gray-600 font-medium truncate max-w-[140px]"
                            title={item.ou_name}
                          >
                            <i class="fa-solid fa-sitemap text-[9px] mr-0.5 text-gray-400"></i>
                            {item.ou_name}
                          </span>
                        </div>

                        <div class="text-sm text-gray-800 font-medium leading-snug line-clamp-3">
                          {item.description}
                        </div>
                      </div>

                      <div class="flex flex-col items-end gap-0.5 shrink-0">
                        <span
                          class="text-[11px] font-semibold font-mono px-1 text-gray-500 group-hover:text-aurora_blue_light transition-colors bg-gray-50 border rounded-sm"
                          title="Block Height"
                        >
                          #{block.index}
                        </span>
                        <span
                          class="text-[10px] font-mono px-1 text-gray-400 group-hover:text-aurora_blue_light transition-colors bg-gray-50 border rounded-sm"
                          title={String.downcase(block.hash)}
                        >
                          {String.slice(String.downcase(block.hash), 0..7)}
                        </span>
                      </div>
                    </div>
                  </.activity_link>

                  <div
                    :if={item.proposal_ref}
                    class="px-3.5 py-1.5 bg-purple-50/50 border-t border-purple-100/70 flex items-center gap-1.5 text-[11px] text-purple-700"
                  >
                    <i class="fa-solid fa-hand text-[10px] text-purple-500 shrink-0"></i>
                    <span class="text-purple-600/80 shrink-0">Vía propuesta:</span>
                    <.link
                      patch={item.proposal_ref.link}
                      class="font-semibold hover:underline truncate"
                    >
                      {item.proposal_ref.title}
                    </.link>
                  </div>
                </div>
              <% end %>

              <div
                :if={context.has_more}
                id="infinite-scroll-sentinel"
                phx-hook="InfiniteScroll"
                phx-target={@myself}
                class="h-4 w-full"
              >
                <.loading_spinner size="small" />
              </div>
            <% end %>
          </div>
        </.async_result>
      </AuroraGov.Web.CoreComponents.side_panel_layout>
    </div>
    """
  end

  attr :to, :string, default: nil
  slot :inner_block, required: true

  defp activity_link(%{to: to} = assigns) when is_nil(to) or to == "" do
    ~H"""
    <div>{render_slot(@inner_block)}</div>
    """
  end

  defp activity_link(assigns) do
    ~H"""
    <.link patch={@to} class="block cursor-pointer">{render_slot(@inner_block)}</.link>
    """
  end

  defp format_date(nil), do: "-"

  defp format_date(date) do
    Calendar.strftime(date, "%d %b · %H:%M",
      abbreviated_month_names: fn month ->
        Enum.at(~w(ene feb mar abr may jun jul ago sep oct nov dic), month - 1)
      end
    )
  end
end
