defmodule AuroraGov.Web.Live.Panel.Agreements do
  require Logger
  use AuroraGov.Web, :live_component

  alias AuroraGov.Context.AgreementContext
  alias AuroraGov.Projector.Model.Agreement
  alias AuroraGov.Utils.OUTree
  alias AuroraGov.Web.Utils.Markdown

  @impl true
  def mount(socket) do
    socket =
      socket
      |> assign(:agreements, [])
      |> assign(:filter, "all")
      |> assign(:search, "")
      |> assign(:loading, true)

    {:ok, socket}
  end

  @impl true
  def update(%{agreement_event: {type, data}}, socket) do
    current_ou_id = socket.assigns.app_context.current_ou_id
    event_ou_id = Map.get(data, :ou_id)

    relevant? =
      type in [:agreement_enacted, :agreement_updated, :agreement_repealed] and
        is_binary(current_ou_id) and
        (is_nil(event_ou_id) or event_ou_id in OUTree.ou_tree_list(current_ou_id))

    socket = if relevant?, do: load_agreements(socket), else: socket
    {:ok, socket}
  end

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(:app_context, assigns.app_context)
      |> load_agreements()

    {:ok, socket}
  end

  @impl true
  def handle_event("update_filter", %{"filter" => filter}, socket) do
    {:noreply, assign(socket, :filter, filter)}
  end

  @impl true
  def handle_event("search", %{"search" => query}, socket) do
    {:noreply, assign(socket, :search, query)}
  end

  defp load_agreements(socket) do
    ou_id = socket.assigns.app_context.current_ou_id

    socket
    |> assign(:loading, true)
    |> start_async(:load_agreements_data, fn ->
      AgreementContext.list_agreements_for_ou(ou_id)
    end)
  end

  @impl true
  def handle_async(:load_agreements_data, {:ok, agreements}, socket) do
    socket =
      socket
      |> assign(:loading, false)
      |> assign(:agreements, agreements)

    {:noreply, socket}
  end

  def handle_async(:load_agreements_data, result, socket) do
    Logger.warning("Error loading agreements: #{inspect(result)}")

    socket =
      socket
      |> assign(:loading, false)
      |> put_flash(:error, "No se pudieron cargar los acuerdos.")

    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    today = Date.utc_today()

    filtered_agreements =
      assigns.agreements
      |> filter_by_status(assigns.filter, today)
      |> filter_by_search(assigns.search)

    assigns =
      assigns
      |> assign(:today, today)
      |> assign(:filtered_agreements, filtered_agreements)

    ~H"""
    <div class="w-full h-full">
      <div class="flex w-full min-h-12 flex-wrap flex-row justify-between items-center gap-3 mb-5">
        <.filter_button_group
          options={[
            %{label: "Todos", value: "all"},
            %{label: "Vigentes", value: "active"},
            %{label: "Programados", value: "scheduled"},
            %{label: "Vencidos", value: "expired"},
            %{label: "Derogados", value: "repealed"}
          ]}
          selected={@filter}
          on_select="update_filter"
          phx_target={@myself}
        />

        <div class="flex flex-row items-center gap-2 sm:gap-3 w-full sm:w-auto justify-end">
          <.search_box
            value={@search}
            placeholder="Buscar acuerdos..."
            phx_target={@myself}
          />

          <.action_dropdown id="agreements-actions">
            <:item
              icon="fa-solid fa-plus"
              label="Promulgar Acuerdo"
              proposal_ou_origin={@app_context.current_ou_id}
              proposal_ou_end={@app_context.current_ou_id}
              proposal_power_id="org.agreement.enact"
            />
          </.action_dropdown>
        </div>
      </div>

      <%= if @loading do %>
        <div class="w-full py-20 flex justify-center items-center">
          <.loading_spinner size="double_large" />
        </div>
      <% else %>
        <%= if Enum.empty?(@filtered_agreements) do %>
          <div class="flex flex-col items-center justify-center py-20 bg-gray-50 rounded-2xl border-2 border-dashed border-gray-200">
            <i class="fa-solid fa-handshake-simple text-5xl text-gray-300 mb-4"></i>
            <h3 class="text-lg font-semibold text-gray-700">No se encontraron acuerdos</h3>
            <p class="text-sm text-gray-400 mt-1 mb-2 text-center max-w-md">
              Crea una propuesta de gobernanza para promulgar un acuerdo aplicable a esta unidad y sus subunidades.
            </p>
          </div>
        <% else %>
          <div class="flex flex-col gap-4">
            <%= for agreement <- @filtered_agreements do %>
              <% effective_status = Agreement.effective_status(agreement, @today) %>
              <% days_left = Agreement.days_until_expiration(agreement, @today) %>
              <% inherited? = agreement.ou_id != @app_context.current_ou_id %>

              <div class="flex flex-col bg-white rounded-2xl border border-gray-100 shadow-sm hover:shadow-md hover:border-teal-200 transition-all duration-200 overflow-hidden">
                <div class="p-5 sm:p-6 flex-1 flex flex-col">
                  <div class="flex flex-wrap items-start justify-between gap-2 mb-2">
                    <.link
                      patch={
                        ~p"/app/agreements/#{agreement.agreement_id}?context=#{@app_context.current_ou_id}"
                      }
                      class="block hover:text-aurora_orange group flex-1 min-w-0"
                    >
                      <h3 class="text-lg font-bold text-gray-900 group-hover:text-aurora_orange transition-colors flex items-center gap-2">
                        <i class="fa-solid fa-handshake-simple text-teal-600 shrink-0"></i>
                        <span class="truncate">{agreement.title}</span>
                      </h3>
                    </.link>

                    <span class="text-[11px] font-mono font-semibold text-gray-500 bg-gray-100 px-2 py-0.5 rounded-md shrink-0">
                      v{agreement.version}
                    </span>
                  </div>

                  <div class="flex flex-wrap items-center gap-2">
                    <.agreement_id_badge id={agreement.agreement_id} size="sm" />
                    <.agreement_status_badge status={effective_status} />

                    <span
                      :if={inherited?}
                      class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-semibold bg-indigo-50 text-indigo-700 border border-indigo-200"
                      title={"Promulgado en #{ou_name(agreement)}"}
                    >
                      <i class="fa-solid fa-sitemap text-[9px]"></i>
                      Heredado · {ou_name(agreement)}
                    </span>

                    <span
                      :if={is_integer(days_left) and days_left <= 15}
                      class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-semibold bg-amber-50 text-amber-700 border border-amber-200"
                    >
                      <i class="fa-solid fa-hourglass-half text-[9px]"></i>
                      {if days_left == 0, do: "Vence hoy", else: "Vence en #{days_left} días"}
                    </span>
                  </div>

                  <p class="text-sm text-gray-600 mt-3 line-clamp-2">
                    {Markdown.to_plain_text(agreement.body)}
                  </p>

                  <div class="mt-4 pt-3 border-t border-gray-100 flex flex-wrap items-center justify-between gap-3 text-xs text-gray-500">
                    <div class="flex flex-wrap items-center gap-4">
                      <span class="flex items-center gap-1.5">
                        <i class="fa-regular fa-calendar-check text-emerald-600"></i>
                        <span>Inicio: <b class="text-gray-700">{format_date(agreement.valid_from)}</b></span>
                      </span>
                      <span class="flex items-center gap-1.5">
                        <i class="fa-regular fa-calendar-xmark text-gray-400"></i>
                        <span>
                          Fin:
                          <b class="text-gray-700">
                            {if agreement.valid_until,
                              do: format_date(agreement.valid_until),
                              else: "Indefinido"}
                          </b>
                        </span>
                      </span>
                    </div>

                    <.link
                      patch={
                        ~p"/app/agreements/#{agreement.agreement_id}?context=#{@app_context.current_ou_id}"
                      }
                      class="text-xs font-semibold text-aurora_orange hover:underline flex items-center gap-1"
                    >
                      Ver detalle <i class="fa-solid fa-arrow-right text-[10px]"></i>
                    </.link>
                  </div>
                </div>
              </div>
            <% end %>
          </div>
        <% end %>
      <% end %>
    </div>
    """
  end

  defp filter_by_status(agreements, "all", _today), do: agreements

  defp filter_by_status(agreements, status, today) do
    Enum.filter(agreements, fn a ->
      to_string(Agreement.effective_status(a, today)) == status
    end)
  end

  defp filter_by_search(agreements, query) when is_binary(query) do
    trimmed = String.trim(query)

    if trimmed == "" do
      agreements
    else
      q = String.downcase(trimmed)

      Enum.filter(agreements, fn a ->
        String.contains?(String.downcase(a.title || ""), q) or
          String.contains?(String.downcase(a.body || ""), q) or
          String.contains?(String.downcase(a.agreement_id || ""), q)
      end)
    end
  end

  defp filter_by_search(agreements, _), do: agreements

  defp ou_name(%{ou: %{ou_name: name}}) when is_binary(name) and name != "", do: name
  defp ou_name(%{ou_id: ou_id}), do: ou_id

  defp format_date(nil), do: "-"
  defp format_date(%Date{} = date), do: Calendar.strftime(date, "%d/%m/%Y")
end
