defmodule JidoLab.Catalog do
  @moduledoc "Discover runnable scenarios, planned examples, and archived source."

  @page_size 50
  @retired_ids %{"marketplace-counter" => "marketplace-demand"}

  def all do
    references = JidoLab.References.all()
    plans = JidoLab.Plans.all()
    follow_ups = plans |> Enum.filter(& &1.follow_up_to) |> Enum.group_by(& &1.follow_up_to)
    predecessors = Enum.group_by(references, & &1.successor)

    (runnable() ++ plans ++ references)
    |> Enum.map(fn entry ->
      Map.merge(entry, %{
        predecessors: Map.get(predecessors, entry.id, []),
        follow_ups: Map.get(follow_ups, entry.id, [])
      })
    end)
    |> Enum.sort_by(&{&1.chapter, &1.group, &1.kind != :runnable, &1.title})
  end

  def kind_label(:runnable), do: "Runnable"
  def kind_label(:planned), do: "Planned"
  def kind_label(:reference), do: "Source only"

  def entry_label(%{live_view: _}), do: "Interactive"
  def entry_label(%{kind: kind}), do: kind_label(kind)

  def fetch(entries, id) do
    id = Map.get(@retired_ids, id, id)
    Enum.find(entries, &(&1.id == id))
  end

  def page(entries, params) do
    kind = choice(params["kind"], ["runnable", "interactive", "planned", "reference"])
    entries = browse_entries(entries, kind)
    chapter = choice(params["chapter"], options(entries, :chapter))
    chapter_entries = filter(entries, :chapter, chapter)
    group = choice(params["group"], options(chapter_entries, :group))
    query = query_text(params["q"])

    available = Enum.filter(entries, &matches?(&1, query, kind))
    matches = available |> filter(:chapter, chapter) |> filter(:group, group)

    count = length(matches)
    pages = max(1, div(count + @page_size - 1, @page_size))
    current = params["page"] |> page_number() |> min(pages)

    %{
      query: query,
      chapter: chapter,
      group: group,
      kind: kind,
      navigation: navigation(entries, available),
      sections: matches |> Enum.slice((current - 1) * @page_size, @page_size) |> sections(),
      current: current,
      pages: pages,
      count: count
    }
  end

  def params(page, number) do
    %{"q" => page.query, "chapter" => page.chapter, "group" => page.group, "kind" => page.kind}
    |> Map.reject(fn {_key, value} -> value == "" end)
    |> then(fn filters -> if number > 1, do: Map.put(filters, "page", number), else: filters end)
  end

  defp browse_entries(entries, "reference"), do: Enum.filter(entries, &(&1.kind == :reference))

  defp browse_entries(entries, _kind) do
    Enum.reject(entries, &(&1.kind == :reference or &1[:follow_up_to] != nil))
  end

  defp navigation(entries, available) do
    chapter_counts = Enum.frequencies_by(available, & &1.chapter)
    group_counts = Enum.frequencies_by(available, &{&1.chapter, &1.group})

    for [%{chapter: chapter} | _] = chapter_entries <- Enum.chunk_by(entries, & &1.chapter) do
      groups =
        for group <- options(chapter_entries, :group),
            do: {group, Map.get(group_counts, {chapter, group}, 0)}

      {chapter, Map.get(chapter_counts, chapter, 0), groups}
    end
  end

  defp sections(entries) do
    for [first | _] = section <- Enum.chunk_by(entries, &{&1.chapter, &1.group}),
        do: {first.chapter, first.group, section}
  end

  defp runnable do
    for module <- Application.spec(:jido_lab, :modules),
        match?(["JidoLab", "Scenarios" | _], Module.split(module)),
        Code.ensure_loaded?(module),
        function_exported?(module, :source_files, 0) do
      module.definition()
      |> Map.merge(%{module: module, kind: :runnable, files: module.source_files()})
    end
  end

  defp matches?(entry, query, kind) do
    words = query |> String.downcase() |> String.split()

    related = Map.get(entry, :predecessors, []) ++ Map.get(entry, :follow_ups, [])

    text =
      [entry | related]
      |> Enum.map_join(" ", fn item ->
        Enum.join(
          [
            item.id,
            item.chapter,
            item.group,
            item.title,
            item.description | item[:packages] || []
          ],
          " "
        )
      end)
      |> String.downcase()

    matches_kind?(entry, kind) and
      Enum.all?(words, &String.contains?(text, &1))
  end

  defp matches_kind?(_entry, ""), do: true
  defp matches_kind?(entry, "interactive"), do: Map.has_key?(entry, :live_view)
  defp matches_kind?(entry, kind), do: Atom.to_string(entry.kind) == kind

  defp options(entries, key),
    do: entries |> Enum.map(&Map.fetch!(&1, key)) |> Enum.uniq() |> Enum.sort()

  defp choice(value, allowed), do: if(value in allowed, do: value, else: "")
  defp filter(entries, _key, ""), do: entries
  defp filter(entries, key, value), do: Enum.filter(entries, &(Map.fetch!(&1, key) == value))

  defp query_text(value) when is_binary(value), do: String.slice(value, 0, 120)
  defp query_text(_value), do: ""

  defp page_number(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> max(number, 1)
      _ -> 1
    end
  end

  defp page_number(value) when is_integer(value), do: max(value, 1)
  defp page_number(_value), do: 1
end
