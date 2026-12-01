defmodule AuroraGov.Web.Utils.Markdown do
  @moduledoc """
  Utilidades para renderizar contenido Markdown de forma segura (protegido contra XSS)
  y generar extractos en texto plano para tarjetas y resúmenes.
  """

  @earmark_opts [
    gfm: true,
    breaks: true,
    pure_links: true,
    smartypants: false
  ]

  @doc """
  Convierte texto Markdown a HTML sanitizado seguro para renderizar con `Phoenix.HTML.raw/1`.
  """
  def to_html(nil), do: ""
  def to_html(""), do: ""

  def to_html(text) when is_binary(text) do
    html =
      case Earmark.as_html(text, @earmark_opts) do
        {:ok, rendered, _messages} -> rendered
        {:error, rendered, _messages} when is_binary(rendered) -> rendered
        _ -> Phoenix.HTML.html_escape(text) |> Phoenix.HTML.safe_to_string()
      end

    HtmlSanitizeEx.markdown_html(html)
  end

  def to_html(other), do: other |> to_string() |> to_html()

  @doc """
  Convierte Markdown a texto plano limpio (sin etiquetas HTML ni símbolos Markdown)
  para mostrar extractos legibles en tarjetas o listados.
  """
  def to_plain_text(nil), do: ""
  def to_plain_text(""), do: ""

  def to_plain_text(text) when is_binary(text) do
    text
    |> to_html()
    |> String.replace(~r/<\/(p|div|li|h[1-6]|blockquote|tr|br)\s*\/?>/i, " ")
    |> HtmlSanitizeEx.strip_tags()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  def to_plain_text(other), do: other |> to_string() |> to_plain_text()
end
