defmodule Jido.Lab.DocumentationChecks.Checks do
  alias Jido.Realm

  def links(context, paths) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, issues} ->
      with {:ok, %{content: markdown}} <- Realm.file(context, :docs, :read, path),
           {:ok, document} <- MDEx.parse_document(markdown),
           {:ok, broken} <- check_document(context, document, path) do
        {:cont, {:ok, issues ++ broken}}
      else
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, issues} -> {:ok, %{issues: issues}}
      {:error, _} = error -> error
    end
  end

  defp check_document(context, document, source) do
    references =
      for %MDEx.Link{url: url, sourcepos: %{start: {line, _}}} <- document,
          %URI{scheme: nil, host: nil, path: path} <- [URI.parse(url)],
          is_binary(path) do
        %{source: source, line: line, destination: URI.decode(path)}
      end

    Enum.reduce_while(references, {:ok, []}, fn reference, {:ok, broken} ->
      parent = "/" <> Path.dirname(reference.source)
      expanded = reference.destination |> Path.expand(parent) |> Path.relative_to("/")

      case Realm.file(context, :docs, :read, expanded) do
        {:ok, _} -> {:cont, {:ok, broken}}
        {:error, :not_found} -> {:cont, {:ok, broken ++ [reference]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  def labels(html) do
    tree = LazyHTML.from_document(html)

    labels =
      for label <- LazyHTML.query(tree, "label[for]"),
          String.trim(LazyHTML.text(label)) != "",
          id <- LazyHTML.attribute(label, "for"),
          into: MapSet.new(),
          do: id

    fields =
      for field <- LazyHTML.query(tree, "input[type=text], input[type=email], input[type=tel]"),
          id <- LazyHTML.attribute(field, "id"),
          not MapSet.member?(labels, id),
          Enum.all?(LazyHTML.attribute(field, "aria-label"), &(String.trim(&1) == "")),
          do: "input##{id} needs a label"

    images =
      for id <- tree |> LazyHTML.query("img:not([alt])") |> LazyHTML.attribute("id"),
          do: "img##{id} needs alternative text"

    {:ok, %{issues: fields ++ images}}
  end
end
