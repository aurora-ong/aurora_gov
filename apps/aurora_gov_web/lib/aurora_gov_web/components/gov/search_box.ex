defmodule AuroraGov.Web.Components.SearchBox do
  @moduledoc """
  Cuadro de búsqueda estándar para las barras de herramientas de todos los módulos de AuroraGov.

  Incluye ícono de lupa, debounce configurable, indicador de carga durante peticiones LiveView
  y botón para limpiar el término actual.

  ## Ejemplo

      <.search_box
        value={@search}
        placeholder="Buscar acuerdos..."
        phx_target={@myself}
      />
  """

  use Phoenix.Component

  attr :id, :string, default: nil, doc: "ID opcional del formulario/input"
  attr :name, :string, default: "search", doc: "Nombre del campo enviado en el evento"
  attr :value, :string, default: "", doc: "Valor actual de la búsqueda"
  attr :placeholder, :string, default: "Buscar...", doc: "Texto placeholder"
  attr :on_search, :string, default: "search", doc: "Nombre del evento phx-change / phx-submit"
  attr :phx_target, :any, default: nil, doc: "Target opcional de LiveComponent"
  attr :debounce, :integer, default: 250, doc: "Debounce en milisegundos"
  attr :class, :string, default: "", doc: "Clases CSS adicionales para el contenedor"

  def search_box(assigns) do
    has_value = is_binary(assigns.value) and assigns.value != ""
    assigns = assign(assigns, :has_value, has_value)

    ~H"""
    <form
      id={@id}
      phx-submit={@on_search}
      phx-change={@on_search}
      phx-target={@phx_target}
      class={["relative group flex-1 sm:flex-initial w-full sm:w-56 md:w-64", @class]}
    >
      <div class="relative flex items-center">
        <div class="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-gray-400 group-focus-within:text-aurora_orange transition-colors">
          <i class="fa-solid fa-magnifying-glass text-xs"></i>
        </div>

        <input
          type="search"
          name={@name}
          value={@value}
          placeholder={@placeholder}
          autocomplete="off"
          phx-debounce={@debounce}
          class="block w-full pl-9 pr-8 py-2 text-sm text-gray-800 bg-white border border-gray-200 rounded-lg shadow-sm placeholder:text-gray-400 focus:outline-none focus:ring-1 focus:ring-aurora_orange focus:border-aurora_orange transition-colors [&::-webkit-search-cancel-button]:hidden"
        />

        <div class="absolute inset-y-0 right-0 pr-2.5 flex items-center">
          <span class="hidden group-[.phx-change-loading]:inline-flex items-center pointer-events-none">
            <i class="fa-solid fa-circle-notch fa-spin text-xs text-aurora_orange"></i>
          </span>

          <button
            :if={@has_value}
            type="button"
            phx-click={@on_search}
            phx-value-search=""
            phx-target={@phx_target}
            aria-label="Limpiar búsqueda"
            class="group-[.phx-change-loading]:hidden w-5 h-5 rounded-full flex items-center justify-center text-gray-400 hover:text-gray-600 hover:bg-gray-100 transition-colors"
          >
            <i class="fa-solid fa-xmark text-xs"></i>
          </button>
        </div>
      </div>
    </form>
    """
  end
end
