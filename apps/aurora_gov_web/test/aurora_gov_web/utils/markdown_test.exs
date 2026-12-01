defmodule AuroraGov.Web.Utils.MarkdownTest do
  use ExUnit.Case, async: true

  alias AuroraGov.Web.Utils.Markdown

  describe "to_html/1" do
    test "renders headings, bold, lists, blockquotes and GFM tables" do
      md = """
      # Artículo 1

      Este acuerdo establece **normas claras** y *transparentes*:

      - Punto uno
      - Punto dos

      > Cita importante

      | Rol | Responsabilidad |
      | --- | --- |
      | Coordinación | Seguimiento |
      """

      html = Markdown.to_html(md)

      assert html =~ ~r/<h1>\s*Artículo 1\s*<\/h1>/
      assert html =~ "<strong>normas claras</strong>"
      assert html =~ "<em>transparentes</em>"
      assert html =~ "<ul>"
      assert html =~ ~r/<li>\s*Punto uno\s*<\/li>/
      assert html =~ "<blockquote>"
      assert html =~ "<table>"
      assert html =~ "Coordinación"
    end

    test "sanitizes dangerous XSS payloads" do
      malicious = """
      Hola <script>alert('xss')</script>
      <img src="x" onerror="alert(1)" />
      [click](javascript:alert(1))
      """

      html = Markdown.to_html(malicious)

      refute html =~ "<script"
      refute html =~ "onerror"
      refute html =~ "javascript:"
      assert html =~ "Hola"
    end

    test "handles nil and empty strings safely" do
      assert Markdown.to_html(nil) == ""
      assert Markdown.to_html("") == ""
    end
  end

  describe "to_plain_text/1" do
    test "strips markdown syntax and HTML tags for clean card excerpts" do
      md = """
      ## Artículo 1

      Se acuerda **priorizar** la [transparencia](https://example.com) en todos los equipos.
      """

      plain = Markdown.to_plain_text(md)

      assert plain == "Artículo 1 Se acuerda priorizar la transparencia en todos los equipos."
      refute plain =~ "##"
      refute plain =~ "**"
      refute plain =~ "<"
    end
  end
end
