defmodule Jido.Lab.ResearchReproducibility.Passages do
  @source Path.join(__DIR__, "passages.md")
  @external_resource @source
  @text File.read!(@source)
  @sections Map.new(
              Regex.scan(~r/^## (P\d+) [^\n]+\n+(.*?)(?=^## |\z)/ms, @text,
                capture: :all_but_first
              ),
              fn [id, text] -> {id, text} end
            )

  def text, do: @text

  def grade(claims) do
    submitted = Enum.group_by(claims, & &1["id"])
    reference = reference()

    if MapSet.new(Map.keys(submitted)) == MapSet.new(Map.keys(reference)) do
      issues =
        Enum.flat_map(Enum.sort(reference), fn {id, expected} ->
          case Map.fetch!(submitted, id) do
            [claim] -> differences(id, claim, expected)
            _ -> [%{claim: id, field: "duplicate"}]
          end
        end)

      {:ok, %{claims: claims, supported: map_size(reference) - affected(issues), issues: issues}}
    else
      {:error, :wrong_claim_set}
    end
  end

  defp reference do
    current = fact("P02", ~r/mean wait of (\d+) minutes/) |> String.to_integer()
    pilot = fact("P03", ~r/mean wait of (\d+) minutes/) |> String.to_integer()
    sample = fact("P01", ~r/contains (\d+) ticket observations/) |> String.to_integer()
    scope = fact("P04", ~r/sample covers ([^.]+)\./)

    %{
      "sample_size" => %{"value" => sample, "citations" => ["P01"]},
      "wait_reduction" => %{"value" => current - pilot, "citations" => ["P02", "P03"]},
      "scope" => %{"value" => scope, "citations" => ["P04"]}
    }
  end

  defp fact(id, pattern) do
    [fact] = Regex.run(pattern, Map.fetch!(@sections, id), capture: :all_but_first)
    fact
  end

  defp differences(id, claim, expected) do
    for field <- ["value", "citations"],
        normalized(field, claim[field]) !== expected[field],
        do: %{claim: id, field: field}
  end

  defp normalized("citations", values) when is_list(values), do: Enum.sort(values)
  defp normalized(_field, value), do: value

  defp affected(issues), do: issues |> MapSet.new(& &1.claim) |> MapSet.size()
end
