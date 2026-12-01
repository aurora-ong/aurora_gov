defmodule AuroraGov.Web.Components.FilterButtonGroup do
  use Phoenix.Component
  import AuroraGov.Web.Components.Button

  @doc """
  Renderiza un grupo de botones para filtros de tabla, usando los colores aurora_orange, negro y gris.
  Soporta desplazamiento horizontal (scroll) responsivo en móviles o cuando los botones superan el ancho disponible.

  ## Ejemplo

      <.filter_button_group
        options=[
          %{label: "Todos", value: :all},
          %{label: "Activos", value: :active},
          %{label: "Inactivos", value: :inactive}
        ]
        selected=:all
        on_select={fn value -> ... end}
      />
  """
  attr :options, :list, required: true, doc: "Lista de %{label, value} (con opcionales disabled y title) para los botones"
  attr :selected, :any, required: true, doc: "Valor seleccionado"
  attr :on_select, :any, required: true, doc: "Función o evento a disparar al seleccionar"
  attr :size, :string, default: "lg", doc: "Tamaño: sm | md | lg"
  attr :class, :string, default: "", doc: "Clases CSS adicionales para el contenedor"
  attr :group_class, :string, default: "", doc: "Clases CSS adicionales para el grupo de botones"
  attr :phx_target, :any, default: nil, doc: "Target opcional para el evento phx-click"

  def filter_button_group(assigns) do
    size_classes =
      case assigns.size do
        "sm" -> "!text-xs px-2.5 py-1"
        "md" -> "!text-xs px-3 py-1.5"
        _ -> "!text-sm px-4 py-2 max-sm:px-3"
      end

    assigns = assign(assigns, :size_classes, size_classes)

    ~H"""
    <div class={
      "overflow-x-auto max-w-full min-w-0 py-0.5 scroll-smooth overscroll-x-contain no-scrollbar [scrollbar-width:none] [-ms-overflow-style:none] [&::-webkit-scrollbar]:hidden " <>
      @class
    }>
      <.button_group class={
        "rounded-lg overflow-hidden shadow-sm bg-gray-100 p-0 gap-0 border border-gray-200 min-w-max flex-nowrap shrink-0 " <>
        @group_class
      }>
        <%= for {opt, _idx} <- Enum.with_index(@options) do %>
          <% disabled? = Map.get(opt, :disabled, false) %>
          <.button
            type="button"
            disabled={disabled?}
            title={Map.get(opt, :title)}
            class={
              "transition-colors duration-150 !font-medium focus:z-10 focus:outline-none border-0 shrink-0 whitespace-nowrap " <>
              @size_classes <>
              cond do
                disabled? -> " bg-gray-200 text-gray-400 opacity-60 cursor-not-allowed"
                @selected == opt.value -> " bg-aurora_orange! text-white"
                true -> " bg-gray-400 text-black hover:bg-gray-500 hover:text-white"
              end
            }
            phx-click={if disabled?, do: nil, else: @on_select}
            phx-value-filter={opt.value}
            {if @phx_target && !disabled?, do: ["phx-target": @phx_target], else: []}
          >
            {opt.label}
          </.button>
        <% end %>
      </.button_group>
    </div>
    """
  end
end
