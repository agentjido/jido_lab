defmodule Jido.Lab.Journeys.DocumentWork.TextReview do
  def compare(%{before: before, revised: revised}) do
    sections = Enum.sort(Enum.uniq(Map.keys(before) ++ Map.keys(revised)))

    changes =
      for id <- sections, before[id] != revised[id] do
        describe_change(id, before[id], revised[id])
      end

    {:ok, %{changes: changes}}
  end

  defp describe_change(id, nil, new), do: "Added #{id} | #{new}"
  defp describe_change(id, old, nil), do: "Removed #{id} | #{old}"
  defp describe_change(id, old, new), do: "Changed #{id} | #{old} → #{new}"

  def check_translation(%{source: source, candidate: candidate, glossary: glossary}) do
    expected = placeholders(source)
    actual = placeholders(candidate)

    missing_terms =
      for {from, to} <- Enum.sort(glossary),
          String.contains?(source, from),
          not String.contains?(candidate, to),
          do: "Missing term: #{to}"

    {:ok,
     %{
       issues:
         missing_terms ++
           Enum.map(expected -- actual, &"Missing placeholder: #{&1}") ++
           Enum.map(actual -- expected, &"Extra placeholder: #{&1}")
     }}
  end

  defp placeholders(text), do: Regex.scan(~r/%\{[a-z_]+\}/, text) |> List.flatten()
end
