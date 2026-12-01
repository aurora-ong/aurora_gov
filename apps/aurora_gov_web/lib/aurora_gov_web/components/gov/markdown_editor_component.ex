defmodule AuroraGov.Web.Components.SmartInputs.MarkdownEditor do
  @moduledoc """
  SmartInput reutilizable para campos de texto con soporte Markdown.
  Ofrece un `<textarea>` estándar y una pestaña de **Vista previa** renderizada
  de forma segura con `AuroraGov.Web.Utils.Markdown`.
  """

  use AuroraGov.Web, :live_component

  @impl true
  def mount(socket) do
    {:ok, assign(socket, :mode, :write)}
  end

  @impl true
  def update(assigns, socket) do
    errors =
      if Phoenix.Component.used_input?(assigns.field) do
        Enum.map(assigns.field.errors, &translate_error(&1))
      else
        []
      end

    socket =
      socket
      |> assign(assigns)
      |> assign_new(:placeholder, fn -> nil end)
      |> assign_new(:description, fn -> nil end)
      |> assign(:errors, errors)

    {:ok, socket}
  end

  @impl true
  def handle_event("set_mode", %{"mode" => mode}, socket) when mode in ["write", "preview"] do
    {:noreply, assign(socket, :mode, String.to_existing_atom(mode))}
  end

  @impl true
  def render(assigns) do
    current_value = assigns.field.value || ""
    assigns = assign(assigns, :current_value, current_value)

    ~H"""
    <div class="w-full">
      <div class="flex items-center justify-between gap-2 mb-1.5">
        <label for={@field.id} class="block text-sm font-semibold text-zinc-800">
          {@label}
        </label>

        <div class="inline-flex rounded-lg bg-gray-100 p-0.5 border border-gray-200 text-xs">
          <button
            type="button"
            phx-click="set_mode"
            phx-value-mode="write"
            phx-target={@myself}
            class={[
              "px-2.5 py-1 rounded-md font-medium transition-colors",
              if(@mode == :write,
                do: "bg-white text-gray-900 shadow-sm",
                else: "text-gray-500 hover:text-gray-700"
              )
            ]}
          >
            <i class="fa-solid fa-pen text-[10px] mr-1"></i>Escribir
          </button>
          <button
            type="button"
            phx-click="set_mode"
            phx-value-mode="preview"
            phx-target={@myself}
            class={[
              "px-2.5 py-1 rounded-md font-medium transition-colors",
              if(@mode == :preview,
                do: "bg-white text-gray-900 shadow-sm",
                else: "text-gray-500 hover:text-gray-700"
              )
            ]}
          >
            <i class="fa-regular fa-eye text-[10px] mr-1"></i>Vista previa
          </button>
        </div>
      </div>

      <textarea
        id={@field.id}
        name={@field.name}
        rows="8"
        placeholder={@placeholder}
        class={[
          "block w-full rounded-xl text-zinc-900 focus:ring-1 focus:ring-aurora_orange focus:border-aurora_orange sm:text-sm sm:leading-6 min-h-[10rem] font-mono",
          if(@errors == [], do: "border-zinc-300", else: "border-rose-400 focus:border-rose-400"),
          @mode == :preview && "hidden"
        ]}
      >{Phoenix.HTML.Form.normalize_value("textarea", @current_value)}</textarea>

      <div
        :if={@mode == :preview}
        class="w-full min-h-[10rem] max-h-[24rem] overflow-y-auto rounded-xl border border-gray-200 bg-gray-50/50 p-4"
      >
        <%= if String.trim(@current_value) == "" do %>
          <p class="text-sm text-gray-400 italic">Nada para previsualizar todavía.</p>
        <% else %>
          <.markdown content={@current_value} />
        <% end %>
      </div>

      <p :if={@description} class="mt-1.5 text-xs text-gray-500">
        <i class="fa-brands fa-markdown mr-1 text-gray-400"></i>{@description}
      </p>

      <%= for err <- @errors do %>
        <span class="text-xs text-rose-600 mt-1 block">
          <i class="fa-solid fa-circle-exclamation mr-1"></i>{err}
        </span>
      <% end %>
    </div>
    """
  end
end
