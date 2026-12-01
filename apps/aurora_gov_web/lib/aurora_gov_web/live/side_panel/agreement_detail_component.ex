defmodule AuroraGov.Web.Live.Panel.Side.AgreementDetail do
  require Logger
  use AuroraGov.Web, :live_component

  alias AuroraGov.Context.AgreementContext
  alias AuroraGov.Projector.Model.Agreement
  alias AuroraGov.Web.Utils.ActivityPresenter
  alias AuroraGov.Event.{AgreementEnacted, AgreementUpdated, AgreementRepealed}

  @impl true
  def mount(socket) do
    socket =
      socket
      |> assign(:agreement, nil)
      |> assign(:history, [])
      |> assign(:active_tab, :content)
      |> assign(:loading, true)

    {:ok, socket}
  end

  @impl true
  def handle_event("set_tab", %{"tab" => tab_name}, socket)
      when tab_name in ["content", "history"] do
    {:noreply, assign(socket, :active_tab, String.to_existing_atom(tab_name))}
  end

  @impl true
  def update(%{update: {type, _data}}, socket) do
    socket =
      if type in [:agreement_enacted, :agreement_updated, :agreement_repealed] do
        load_agreement_details(socket)
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign(:agreement_id, assigns.agreement_id)
      |> load_agreement_details()

    {:ok, socket}
  end

  defp load_agreement_details(socket) do
    agreement_id = socket.assigns.agreement_id

    socket
    |> assign(:loading, true)
    |> start_async(:load_detail_data, fn ->
      agreement = AgreementContext.get_agreement(agreement_id)
      history = AgreementContext.list_agreement_history(agreement_id)
      {agreement, history}
    end)
  end

  @impl true
  def handle_async(:load_detail_data, {:ok, {agreement, history}}, socket) do
    socket =
      socket
      |> assign(:loading, false)
      |> assign(:agreement, agreement)
      |> assign(:history, history)

    {:noreply, socket}
  end

  @impl true
  def handle_async(:load_detail_data, result, socket) do
    Logger.warning("Error loading agreement detail data: #{inspect(result)}")

    socket =
      socket
      |> assign(:loading, false)
      |> put_flash(:error, "No se pudieron cargar los detalles del acuerdo.")

    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    today = Date.utc_today()

    effective_status =
      if assigns.agreement, do: Agreement.effective_status(assigns.agreement, today), else: nil

    days_left =
      if assigns.agreement,
        do: Agreement.days_until_expiration(assigns.agreement, today),
        else: nil

    inherited? =
      assigns.agreement != nil and
        assigns.agreement.ou_id != assigns.app_context.current_ou_id

    assigns =
      assigns
      |> assign(:effective_status, effective_status)
      |> assign(:days_left, days_left)
      |> assign(:inherited?, inherited?)

    ~H"""
    <div id={@id} class="h-full">
      <%= if @loading or is_nil(@agreement) do %>
        <div class="w-full h-full flex justify-center items-center">
          <.loading_spinner size="double_large" />
        </div>
      <% else %>
        <AuroraGov.Web.CoreComponents.side_panel_layout close_path={
          AuroraGov.Web.Live.Panel.get_close_path(@socket, @app_context)
        }>
          <:title_slot>
            <div class="flex flex-col gap-2">
              <div class="flex items-center gap-2 text-xs text-teal-700 font-bold uppercase tracking-wider">
                <i class="fa-solid fa-handshake-simple"></i> Detalle de Acuerdo
              </div>
              <h2 class="text-xl sm:text-2xl font-bold text-gray-900 m-0 leading-snug">
                {@agreement.title}
              </h2>
              <div class="flex flex-wrap items-center gap-2">
                <.agreement_id_badge id={@agreement.agreement_id} size="sm" />
                <.agreement_status_badge status={@effective_status} />
                <span class="text-[11px] font-mono font-semibold text-gray-600 bg-gray-100 px-2 py-0.5 rounded-md">
                  v{@agreement.version}
                </span>
              </div>
            </div>
          </:title_slot>

          <div
            :if={@inherited?}
            class="mt-3 p-3 rounded-xl bg-indigo-50/70 border border-indigo-200 flex items-center justify-between gap-2 text-xs text-indigo-800"
          >
            <div class="flex items-center gap-2">
              <i class="fa-solid fa-sitemap text-indigo-500"></i>
              <span>
                Acuerdo heredado de <b>{ou_name(@agreement)}</b>. Aplica a esta unidad y sus subunidades.
              </span>
            </div>
            <.ou_id_badge
              id={@agreement.ou_id}
              size="sm"
              patch={~p"/app/agreements?context=#{@agreement.ou_id}"}
            />
          </div>

          <div class="mt-4 grid grid-cols-2 gap-3 text-xs">
            <div class="p-3 bg-gray-50 rounded-xl border border-gray-100">
              <div class="text-[10px] font-bold uppercase tracking-wider text-gray-400 mb-1">
                Validez / Inicio
              </div>
              <div class="text-sm font-semibold text-gray-800 flex items-center gap-1.5">
                <i class="fa-regular fa-calendar-check text-emerald-600"></i>
                {format_date(@agreement.valid_from)}
              </div>
            </div>

            <div class="p-3 bg-gray-50 rounded-xl border border-gray-100">
              <div class="text-[10px] font-bold uppercase tracking-wider text-gray-400 mb-1">
                Finalización
              </div>
              <div class="text-sm font-semibold text-gray-800 flex items-center gap-1.5">
                <i class="fa-regular fa-calendar-xmark text-gray-400"></i>
                <%= if @agreement.valid_until do %>
                  {format_date(@agreement.valid_until)}
                <% else %>
                  <span>Indefinido</span>
                <% end %>
              </div>
              <div
                :if={is_integer(@days_left) and @days_left <= 15}
                class="text-[10px] font-semibold text-amber-700 mt-1"
              >
                <i class="fa-solid fa-hourglass-half mr-1"></i>
                {if @days_left == 0, do: "Vence hoy", else: "Vence en #{@days_left} días"}
              </div>
            </div>
          </div>

          <div
            :if={@agreement.status == :repealed and @agreement.repealed_at}
            class="mt-3 p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 flex items-center gap-2"
          >
            <i class="fa-solid fa-ban"></i>
            <span>
              Este acuerdo fue derogado el <b>{format_datetime(@agreement.repealed_at)}</b>.
            </span>
          </div>

          <div
            :if={@agreement.status != :repealed}
            class="mt-4 flex flex-wrap items-center gap-2 text-xs bg-gray-50 rounded-xl p-2.5 border border-gray-100"
          >
            <button
              phx-click="open_proposal_create_modal"
              phx-value-proposal_ou_origin={@app_context.current_ou_id}
              phx-value-proposal_ou_end={@agreement.ou_id}
              phx-value-proposal_power_id="org.agreement.update"
              phx-value-power-agreement_id={@agreement.agreement_id}
              phx-value-power-title={@agreement.title}
              phx-value-power-valid_from={iso_date(@agreement.valid_from)}
              phx-value-power-valid_until={iso_date(@agreement.valid_until)}
              phx-value-power-body={@agreement.body}
              class="px-3 py-1.5 text-blue-600 hover:bg-blue-50 rounded-lg transition-colors font-semibold flex items-center gap-1.5"
            >
              <i class="fa-solid fa-pen-to-square"></i> Actualizar
            </button>

            <button
              phx-click="open_proposal_create_modal"
              phx-value-proposal_ou_origin={@app_context.current_ou_id}
              phx-value-proposal_ou_end={@agreement.ou_id}
              phx-value-proposal_power_id="org.agreement.repeal"
              phx-value-power-agreement_id={@agreement.agreement_id}
              class="px-3 py-1.5 text-red-600 hover:bg-red-50 rounded-lg transition-colors font-semibold flex items-center gap-1.5"
            >
              <i class="fa-solid fa-ban"></i> Derogar
            </button>
          </div>

          <!-- Tabs -->
          <div class="mt-6 border-b border-gray-200 shrink-0">
            <nav class="-mb-px flex space-x-6" aria-label="Tabs">
              <button
                phx-click="set_tab"
                phx-value-tab="content"
                phx-target={@myself}
                class={tab_class(@active_tab == :content)}
              >
                <i class="fa-solid fa-file-lines mr-1.5"></i>Texto del acuerdo
              </button>
              <button
                phx-click="set_tab"
                phx-value-tab="history"
                phx-target={@myself}
                class={tab_class(@active_tab == :history)}
              >
                <i class="fa-solid fa-clock-rotate-left mr-1.5"></i>Historial ({length(@history)})
              </button>
            </nav>
          </div>

          <div class="mt-5 pb-6">
            <%= if @active_tab == :content do %>
              <div class="bg-white border border-gray-200 rounded-xl p-4 sm:p-5 shadow-sm">
                <.markdown content={@agreement.body} />
              </div>

              <div class="mt-4 flex flex-wrap items-center gap-4 text-[11px] text-gray-400">
                <span>
                  <i class="fa-solid fa-sitemap mr-1"></i>Unidad origen: <b class="text-gray-600">{ou_name(@agreement)}</b>
                </span>
                <span :if={@agreement.created_at}>
                  <i class="fa-regular fa-clock mr-1"></i>Promulgado: {format_datetime(@agreement.created_at)}
                </span>
                <span :if={@agreement.updated_at}>
                  <i class="fa-solid fa-rotate mr-1"></i>Actualizado: {format_datetime(@agreement.updated_at)}
                </span>
              </div>
            <% end %>

            <%= if @active_tab == :history do %>
              <div class="space-y-3">
                <%= if Enum.empty?(@history) do %>
                  <div class="text-center py-8 bg-gray-50 rounded-xl border border-dashed border-gray-200 text-sm text-gray-500">
                    No hay eventos registrados para este acuerdo.
                  </div>
                <% else %>
                  <%= for block <- @history do %>
                    <% item = ActivityPresenter.present(block, @app_context.current_ou_id) %>
                    <div class="bg-white border border-gray-200 rounded-xl overflow-hidden shadow-sm">
                      <div class="p-3.5 flex items-start justify-between gap-2">
                        <div class="min-w-0 flex-1">
                          <div class="flex flex-wrap items-center gap-2 mb-1">
                            <span class="text-xs font-bold text-gray-800">{item.label}</span>
                            <span class="text-[11px] text-gray-400 font-mono">
                              {format_datetime(block.occurred_at)}
                            </span>
                          </div>
                          <p class="text-xs text-gray-600 leading-relaxed">{item.description}</p>
                        </div>

                        <div class="flex flex-col items-end gap-0.5 shrink-0">
                          <span class="text-[10px] font-mono font-semibold text-gray-500 bg-gray-50 border px-1.5 rounded">
                            #{block.index}
                          </span>
                          <span
                            class="text-[10px] font-mono text-gray-400"
                            title={String.downcase(block.hash)}
                          >
                            {String.slice(String.downcase(block.hash), 0..7)}
                          </span>
                        </div>
                      </div>

                      <div
                        :if={item.proposal_ref}
                        class="px-3.5 py-1.5 bg-purple-50/50 border-t border-purple-100 flex items-center gap-1.5 text-[11px] text-purple-700"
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

                      <%= if match?(%AgreementEnacted{}, block.data) or match?(%AgreementUpdated{}, block.data) do %>
                        <details class="border-t border-gray-100 bg-gray-50/60">
                          <summary class="px-3.5 py-2 text-[11px] font-semibold text-gray-600 cursor-pointer hover:text-gray-900 select-none">
                            Ver contenido de esta versión (v{block.data.version || 1})
                          </summary>
                          <div class="px-3.5 pb-3 pt-1 space-y-2 text-xs text-gray-700">
                            <div class="flex flex-wrap gap-3 text-[11px] text-gray-500">
                              <span>
                                Título: <b class="text-gray-800">{block.data.title}</b>
                              </span>
                              <span>
                                Vigencia:
                                <b class="text-gray-800">
                                  {format_any_date(block.data.valid_from)} — {format_any_date(
                                    block.data.valid_until,
                                    "Indefinido"
                                  )}
                                </b>
                              </span>
                            </div>
                            <div class="bg-white border border-gray-200 rounded-lg p-3">
                              <.markdown content={block.data.body} class="text-xs" />
                            </div>
                          </div>
                        </details>
                      <% end %>

                      <%= if match?(%AgreementRepealed{}, block.data) do %>
                        <div class="px-3.5 py-1.5 bg-red-50/50 border-t border-red-100 text-[11px] text-red-700">
                          <i class="fa-solid fa-ban mr-1"></i>Acuerdo dejado sin efecto.
                        </div>
                      <% end %>
                    </div>
                  <% end %>
                <% end %>
              </div>
            <% end %>
          </div>
        </AuroraGov.Web.CoreComponents.side_panel_layout>
      <% end %>
    </div>
    """
  end

  defp tab_class(true),
    do:
      "border-aurora_orange text-aurora_orange whitespace-nowrap py-3 px-1 border-b-2 font-medium text-sm"

  defp tab_class(false),
    do:
      "border-transparent text-gray-500 hover:text-gray-700 hover:border-gray-300 whitespace-nowrap py-3 px-1 border-b-2 font-medium text-sm"

  defp ou_name(%{ou: %{ou_name: name}}) when is_binary(name) and name != "", do: name
  defp ou_name(%{ou_id: ou_id}), do: ou_id

  defp iso_date(nil), do: ""
  defp iso_date(%Date{} = date), do: Date.to_iso8601(date)

  defp format_date(nil), do: "-"
  defp format_date(%Date{} = date), do: Calendar.strftime(date, "%d/%m/%Y")

  defp format_any_date(val, fallback \\ "-")
  defp format_any_date(nil, fallback), do: fallback
  defp format_any_date("", fallback), do: fallback
  defp format_any_date(%Date{} = date, _fallback), do: Calendar.strftime(date, "%d/%m/%Y")

  defp format_any_date(str, fallback) when is_binary(str) do
    case Date.from_iso8601(str) do
      {:ok, date} -> Calendar.strftime(date, "%d/%m/%Y")
      _ -> fallback
    end
  end

  defp format_datetime(nil), do: "-"
  defp format_datetime(dt), do: Calendar.strftime(dt, "%d/%m/%Y %H:%M")
end
