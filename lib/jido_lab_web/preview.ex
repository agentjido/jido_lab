defmodule JidoLabWeb.Preview do
  @moduledoc "HTML previews for lab guides and catalog source files."

  def markdown(text) do
    text
    |> MDEx.to_html!(extension: [table: true, strikethrough: true, tasklist: true])
    |> Phoenix.HTML.raw()
  end

  def source({:source, text}, name, focus), do: highlight(text, name, focus)

  def source({:archive, path}, name, focus) do
    path = Application.app_dir(:jido_lab, Path.join("priv/references", path))

    case File.read(path) do
      {:ok, text} -> highlight(text, name, focus)
      {:error, _} -> Phoenix.HTML.html_escape("Source preview unavailable.")
    end
  end

  defp highlight(text, name, focus) do
    language =
      case Path.extname(name) do
        extension when extension in [".md", ".livemd"] -> "markdown"
        ".heex" -> "heex"
        ".json" -> "json"
        _ -> "elixir"
      end

    options = [language: language, theme: "github_dark", line_numbers: true]

    options =
      case find_line(text, focus) do
        nil -> options
        line -> Keyword.put(options, :highlight_lines, %{lines: [line], class: "wb-code-focus"})
      end

    case Lumis.highlight(text, formatter: {:html_inline, options}) do
      {:ok, html} ->
        Phoenix.HTML.raw(html)

      {:error, _reason} ->
        {:safe, escaped} = Phoenix.HTML.html_escape(text)
        Phoenix.HTML.raw(["<pre><code>", escaped, "</code></pre>"])
    end
  end

  defp find_line(text, focus) when is_binary(focus) and byte_size(focus) in 1..240 do
    text
    |> String.split("\n")
    |> Enum.find_index(&String.contains?(&1, focus))
    |> case do
      nil -> nil
      index -> index + 1
    end
  end

  defp find_line(_text, _focus), do: nil
end
