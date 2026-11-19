defmodule JidoLabWeb.Preview do
  @moduledoc "HTML previews for lab guides and catalog source files."

  def markdown(text) do
    text
    |> MDEx.to_html!(extension: [table: true, strikethrough: true, tasklist: true])
    |> Phoenix.HTML.raw()
  end

  def source({:source, text}), do: highlight(text)

  def source({:archive, name}) do
    path = Application.app_dir(:jido_lab, Path.join("priv/references", name))

    case File.read(path) do
      {:ok, text} -> highlight(text)
      {:error, _} -> Phoenix.HTML.html_escape("Source preview unavailable.")
    end
  end

  defp highlight(text) do
    case Lumis.highlight(text,
           formatter: {:html_inline, language: "elixir", theme: "github_light"}
         ) do
      {:ok, html} ->
        Phoenix.HTML.raw(html)

      {:error, _reason} ->
        {:safe, escaped} = Phoenix.HTML.html_escape(text)
        Phoenix.HTML.raw(["<pre><code>", escaped, "</code></pre>"])
    end
  end
end
