defmodule AuroraGov.Web.Components.SmartInputs.AgreementSelector do
  use AuroraGov.Web, :live_component
  use Phoenix.Component

  alias AuroraGov.Context.AgreementContext
  alias AuroraGov.Projector.Model.Agreement

  @impl true
  def update(assigns, socket) do
    ou_id =
      assigns[:ou_id] ||
        (assigns[:app_context] && assigns.app_context.current_ou_id)

    selected_agreement =
      if assigns.field.value not in [nil, ""] do
        AgreementContext.get_agreement(assigns.field.value)
      end

    socket =
      socket
      |> assign(assigns)
      |> assign(:ou_id, ou_id)
      |> assign_new(:query, fn -> "" end)
      |> assign_new(:suggestions, fn -> [] end)
      |> assign(:selected_agreement, selected_agreement)
      |> assign(:errors, Enum.map(assigns.field.errors, &translate_error(&1)))

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="relative w-full">
      <label class="block text-sm font-semibold text-gray-700 mb-1">{@label}</label>

      <%= if @selected_agreement do %>
        <div class="flex items-center justify-between p-3.5 bg-teal-50/40 border border-teal-200 rounded-xl">
          <div class="flex items-center gap-3 min-w-0">
            <div class="w-9 h-9 rounded-lg bg-teal-100 flex items-center justify-center text-teal-700 shrink-0">
              <i class="fa-solid fa-handshake-simple text-base"></i>
            </div>
            <div class="min-w-0">
              <div class="text-xs font-bold text-gray-800 truncate">{@selected_agreement.title}</div>
              <div class="text-[10px] text-gray-500">
                ID: {@selected_agreement.agreement_id} · v{@selected_agreement.version} · {status_label(
                  Agreement.effective_status(@selected_agreement)
                )}
              </div>
            </div>
          </div>
          <button
            type="button"
            phx-click="clear"
            phx-target={@myself}
            class="p-1.5 hover:bg-teal-100/70 rounded-lg text-gray-400 hover:text-gray-600 transition shrink-0"
          >
            <i class="fa-solid fa-xmark text-sm"></i>
          </button>
        </div>
        <input type="hidden" name={@field.name} value={@selected_agreement.agreement_id} />
      <% else %>
        <div class="relative">
          <div class="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-gray-400">
            <i class="fa-solid fa-magnifying-glass text-sm"></i>
          </div>
          <input
            type="text"
            phx-keyup="search"
            phx-focus="search"
            phx-target={@myself}
            value={@query}
            placeholder="Busca un acuerdo por título o ID..."
            class="block w-full pl-9 pr-3 py-2.5 bg-gray-50/50 border border-gray-200 rounded-xl focus:bg-white focus:ring-1 focus:ring-aurora_orange focus:border-aurora_orange text-sm placeholder-gray-400"
            autocomplete="off"
          />
          <input type="hidden" name={@field.name} value="" />
        </div>

        <%= if not Enum.empty?(@suggestions) do %>
          <div class="absolute z-20 w-full mt-1.5 bg-white border border-gray-150 rounded-xl shadow-xl max-h-52 overflow-y-auto py-1.5">
            <%= for agreement <- @suggestions do %>
              <button
                type="button"
                phx-click="select"
                phx-value-agreement_id={agreement.agreement_id}
                phx-target={@myself}
                class="w-full px-4 py-2 hover:bg-gray-50 flex items-center justify-between gap-2 text-left transition-colors"
              >
                <div class="min-w-0">
                  <div class="text-xs font-bold text-gray-800 truncate">{agreement.title}</div>
                  <div class="text-[10px] text-gray-400">
                    ID: {agreement.agreement_id} · v{agreement.version}
                  </div>
                </div>
                <span class="text-[9px] px-1.5 py-0.5 bg-teal-50 text-teal-700 rounded font-semibold uppercase tracking-wider shrink-0">
                  {status_label(Agreement.effective_status(agreement))}
                </span>
              </button>
            <% end %>
          </div>
        <% end %>
      <% end %>

      <%= for err <- @errors do %>
        <span class="text-xs text-red-500 mt-1 block">
          <i class="fa-solid fa-circle-exclamation mr-1"></i>{err}
        </span>
      <% end %>
    </div>
    """
  end

  @impl true
  def handle_event("search", params, socket) do
    query = Map.get(params, "value", "")
    ou_id = socket.assigns.ou_id
    agreements = AgreementContext.list_own_agreements(ou_id)

    suggestions =
      if String.trim(query) == "" do
        Enum.take(agreements, 10)
      else
        q = String.downcase(query)

        Enum.filter(agreements, fn a ->
          String.contains?(String.downcase(a.title), q) or
            String.contains?(String.downcase(a.agreement_id), q)
        end)
      end

    {:noreply, assign(socket, query: query, suggestions: suggestions, selected_agreement: nil)}
  end

  @impl true
  def handle_event("select", %{"agreement_id" => agreement_id}, socket) do
    selected = AgreementContext.get_agreement(agreement_id)
    parent_module = socket.assigns[:parent_module] || AuroraGov.Web.Live.Panel.ProposalCreate
    parent_id = socket.assigns[:parent_id] || "modal-proposal_create"

    Phoenix.LiveView.send_update(
      parent_module,
      id: parent_id,
      info: {:agreement_selected, socket.assigns.field.field, selected.agreement_id}
    )

    {:noreply, assign(socket, selected_agreement: selected, suggestions: [], query: "")}
  end

  @impl true
  def handle_event("clear", _params, socket) do
    parent_module = socket.assigns[:parent_module] || AuroraGov.Web.Live.Panel.ProposalCreate
    parent_id = socket.assigns[:parent_id] || "modal-proposal_create"

    Phoenix.LiveView.send_update(
      parent_module,
      id: parent_id,
      info: {:agreement_selected, socket.assigns.field.field, nil}
    )

    {:noreply, assign(socket, selected_agreement: nil, query: "")}
  end

  defp status_label(:active), do: "Vigente"
  defp status_label(:scheduled), do: "Programado"
  defp status_label(:expired), do: "Vencido"
  defp status_label(:repealed), do: "Derogado"
  defp status_label(other), do: to_string(other)
end
