defmodule AuroraGov.Web.Live.Panel.Members do
  require Logger
  use AuroraGov.Web, :live_component
  alias AuroraGov.Context.MembershipContext
  alias AuroraGov.Context.PersonContext
  alias AuroraGov.Web.Presence

  @impl true
  def mount(socket) do
    socket =
      socket
      |> assign(:filter, "active")
      |> assign(:search_query, "")
      |> assign(current_page: 1, total_pages: 0, total_count: 0)
      |> assign(:sort_by, :created_at)
      |> assign(:sort_order, :desc)
      |> assign(:online_person_ids, MapSet.new())
      |> assign(:last_seen_by_person, %{})
      |> stream_configure(:member_list, dom_id: &"member-#{&1.person_id}")
      |> stream(:member_list, [])

    {:ok, socket}
  end

  @impl true
  def update(%{new_membership: member}, socket) do
    current_ou = socket.assigns.app_context.current_ou_id

    socket =
      if member.ou_id == current_ou do
        socket
        |> stream_insert(:member_list, member, at: 0)
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def update(%{updated_membership: member}, socket) do
    current_ou = socket.assigns.app_context.current_ou_id

    socket =
      if member.ou_id == current_ou do
        socket
        |> stream_insert(:member_list, member, at: 0)
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def update(%{revoked_membership: info}, socket) do
    current_ou = socket.assigns.app_context.current_ou_id

    socket =
      if info.ou_id == current_ou do
        socket
        |> stream_delete(:member_list, %{person_id: info.person_id})
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def update(%{presence_changed: _diff}, socket) do
    {:ok, load_members(socket)}
  end

  @impl true
  def update(assigns, socket) do
    needs_reload =
      !Map.has_key?(socket.assigns, :app_context) or
        socket.assigns.app_context.current_ou_id != assigns.app_context.current_ou_id

    socket =
      socket
      |> assign(:app_context, assigns.app_context)
      |> assign(:app_side_panel, assigns[:app_side_panel])

    socket = if needs_reload, do: load_members(socket), else: socket

    {:ok, socket}
  end

  defp load_members(socket) do
    ou_id = socket.assigns.app_context.current_ou_id

    filters = []

    filters =
      case socket.assigns[:filter] do
        "active" ->
          [%{"field" => "membership_status", "op" => "==", "value" => "active"} | filters]

        "inactive" ->
          [%{"field" => "membership_status", "op" => "!=", "value" => "active"} | filters]

        _ ->
          filters
      end

    filters =
      case socket.assigns[:search_query] do
        query when query in [nil, ""] -> filters
        query -> [%{"field" => "search", "op" => "ilike_and", "value" => query} | filters]
      end

    params = %{
      "page" => socket.assigns.current_page,
      "order_by" => [socket.assigns.sort_by],
      "order_directions" => [socket.assigns.sort_order],
      "filters" => filters
    }

    socket
    |> assign(:loading, true)
    |> start_async(:load_data, fn ->
      :timer.sleep(300)

      MembershipContext.list_memberships_by_ou(ou_id, params)
    end)
  end

  @impl true
  def handle_async(:load_data, {:ok, {:ok, {members, meta}}}, socket) do

    person_ids =
    members
    |> Enum.map(& &1.person_id)
    |> Enum.uniq()

    online_person_ids =
      Presence.online_person_ids()

    last_seen_by_person =
      PersonContext.latest_session_activity_by_person_ids(person_ids)

    socket =
      socket
      |> assign(:loading, false)
      |> assign(:current_page, meta.current_page)
      |> assign(:total_pages, meta.total_pages)
      |> assign(:total_count, meta.total_count)
      |> assign(:online_person_ids, online_person_ids)
      |> assign(:last_seen_by_person, last_seen_by_person)
      |> stream(:member_list, members, reset: true)

    {:noreply, socket}
  end

  def handle_async(:load_data, reason, socket) do
    Logger.warning("Error al cargar miembros #{reason}")

    socket =
      socket
      |> assign(:loading, false)
      |> put_flash(:error, "No se pudieron cargar los miembros.")

    {:noreply, socket}
  end

  @impl true
  def handle_event("paginate", %{"page" => page}, socket) do
    {:noreply,
     socket
     |> assign(:current_page, String.to_integer(page))
     |> load_members()}
  end

  @impl true
  def handle_event("update_filter", %{"filter" => filter}, socket) do
    {:noreply,
     socket
     |> assign(:filter, filter)
     |> assign(:current_page, 1)
     |> load_members()}
  end

  @impl true
  def handle_event("search", %{"search" => search}, socket) do
    {:noreply,
     socket
     |> assign(:search_query, search)
     |> assign(:current_page, 1)
     |> load_members()}
  end

  @impl true
  def handle_event("sort", %{"field" => field}, socket) do
    field_atom = String.to_existing_atom(field)

    new_order =
      if socket.assigns.sort_by == field_atom and socket.assigns.sort_order == :asc,
        do: :desc,
        else: :asc

    {:noreply,
     socket
     |> assign(:sort_by, field_atom)
     |> assign(:sort_order, new_order)
     |> load_members()}
  end

  defp activity_status(person_id, online_person_ids, last_seen_by_person) do
    if MapSet.member?(online_person_ids, person_id) do
      :online
    else
      {:offline, Map.get(last_seen_by_person, person_id)}
    end
  end

  defp activity_text(nil), do: "Sin actividad"

  defp activity_text(last_seen) do
    Timex.lformat!(last_seen, "{relative}", "es", :relative)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="w-full h-full">
      <div class="flex w-full min-h-12 flex-wrap sm:flex-nowrap justify-between items-center gap-3 mb-5">
        <.filter_button_group
          options={[
            %{label: "Todos", value: "all"},
            %{label: "Activos", value: "active"},
            %{label: "Inactivos", value: "inactive"}
          ]}
          selected={@filter}
          on_select="update_filter"
          phx_target={@myself}
        />
        <div class="flex flex-row items-center gap-2 sm:gap-3 w-full sm:w-auto justify-end">
          <form phx-submit="search" phx-change="search" phx-target={@myself} class="flex items-center gap-2 flex-1 sm:flex-initial">
            <.search_field name="search" value={@search_query} placeholder="Buscar miembros..." search_button />
          </form>

          <.action_dropdown id="members-actions">
            <:item
              icon="fa-solid fa-hand"
              label="Nuevo miembro"
              proposal_ou_origin={@app_context.current_ou_id}
              proposal_ou_end={@app_context.current_ou_id}
              proposal_power_id="org.membership.start"
            />
          </.action_dropdown>
        </div>
      </div>

      <div class="w-full">
        <.table
          id="membership-table"
          rows={@streams.member_list}
          page={@current_page}
          loading={@loading}
          total_pages={@total_pages}
          total_count={@total_count}
          target={@myself}
          selected_dom_id={
            if assigns[:app_side_panel] && assigns[:app_side_panel].view_id =~ "panel-member-",
              do: "member-" <> assigns[:app_side_panel].view_params.person_id,
              else: nil
          }
          on_paginate="paginate"
          on_sort="sort"
          on_row_click={
            fn membership ->
              params = [context: @app_context.current_ou_id]
              JS.patch(~p"/app/members/#{membership.person_id}?#{params}")
            end
          }
        >
          <:empty_state>
            <div class="flex flex-col items-center justify-center py-4">
              <i class="fa-solid fa-users-between-lines text-4xl text-gray-300 mb-3"></i>
              <h3 class="text-lg font-medium text-gray-900">No se encontraron miembros</h3>
            </div>
          </:empty_state>

          <:col :let={membership} label="Id" field={:person_id}>
            <.person_id_badge id={membership.person.person_id} title={membership.person.person_name} patch={~p"/app/members/#{membership.person.person_id}"} />
          </:col>

          <:col :let={membership} label="Nombre" field={:person_name}>
            {membership.person.person_name}
          </:col>

          <:col :let={membership} label="Actividad" align="center">
            <%= case activity_status(
              membership.person_id,
              @online_person_ids,
              @last_seen_by_person
            ) do %>
              <% :online -> %>
                <div class="inline-flex items-center gap-2 text-emerald-700">
                  <span class="relative flex h-2.5 w-2.5">
                    <span class="absolute inline-flex h-full w-full animate-ping rounded-full bg-emerald-400 opacity-75">
                    </span>
                    <span class="relative inline-flex h-2.5 w-2.5 rounded-full bg-emerald-500">
                    </span>
                  </span>

                  <span class="text-sm font-medium">
                    En línea
                  </span>
                </div>

              <% {:offline, last_seen} -> %>
                <div class="inline-flex items-center gap-2 text-gray-500">
                  <span class="h-2.5 w-2.5 rounded-full bg-gray-300"></span>

                  <span class="text-sm">
                    {activity_text(last_seen)}
                  </span>
                </div>
            <% end %>
          </:col>

          <:col :let={membership} align="center" label="Miembro desde" field={:created_at}>
            {Timex.lformat!(membership.created_at, "{relative}", "es", :relative)}
          </:col>

          <:col :let={membership} label="Rango" align="center" field={:membership_rank}>
            <.membership_rank_badge rank={membership.membership_rank} />
          </:col>

          <:col :let={membership} label="Estado" align="center" field={:membership_status}>
            <.membership_status_badge status={membership.membership_status} />
          </:col>
        </.table>
      </div>
    </div>
    """
  end
end
