defmodule Jido.Lab.Journeys do
  @moduledoc "Organizes every Lab entry by user journey and agent use case."

  @external_resource index = Path.join(__DIR__, "journeys.exs")
  {definitions, _binding} = Code.eval_file(index)
  @definitions definitions

  def all(catalog) do
    entries = Map.new(catalog, &{&1.id, &1})

    journeys =
      for {id, title, description, outcomes, use_cases} <- @definitions do
        %{
          id: id,
          title: title,
          description: description,
          outcomes: outcomes,
          use_cases: Enum.map(use_cases, &use_case(&1, entries))
        }
      end

    assigned =
      for journey <- journeys,
          use_case <- journey.use_cases,
          %{entry: entry} <- use_case.scenarios,
          do: entry.id

    if Enum.sort(assigned) != Enum.sort(Enum.map(catalog, & &1.id)) or
         length(assigned) != map_size(entries) do
      raise "Assign every Lab catalog entry to exactly one use case"
    end

    journeys
  end

  def locate(journeys, journey_id, nil) do
    {Enum.find(journeys, &(&1.id == journey_id)), nil}
  end

  def locate(journeys, journey_id, use_case_id) do
    with %{use_cases: use_cases} = journey <- Enum.find(journeys, &(&1.id == journey_id)),
         %{} = use_case <- Enum.find(use_cases, &(&1.id == use_case_id)) do
      {journey, use_case}
    else
      nil -> {nil, nil}
    end
  end

  def for_scenario(journeys, id) do
    Enum.find_value(journeys, {nil, nil}, fn journey ->
      use_case =
        Enum.find(journey.use_cases, fn use_case ->
          Enum.any?(use_case.scenarios, &(&1.entry.id == id))
        end)

      if use_case, do: {journey, use_case}
    end)
  end

  def filters(params) do
    query =
      case params["q"] do
        value when is_binary(value) -> value |> String.slice(0, 120) |> String.trim()
        _ -> ""
      end

    filters = if query == "", do: %{}, else: %{"q" => query}
    kind = params["kind"]

    if kind in ~w(runnable llm interactive planned reference),
      do: Map.put(filters, "kind", kind),
      else: filters
  end

  def filter(journeys, filters) when map_size(filters) == 0, do: journeys

  def filter(journeys, filters) do
    words = filters |> Map.get("q", "") |> String.downcase() |> String.split()

    for journey <- journeys,
        use_cases = matching_use_cases(journey, words, filters["kind"]),
        use_cases != [] do
      %{journey | use_cases: use_cases}
    end
  end

  defp use_case({id, title, description, scenarios}, entries),
    do: use_case({id, title, description, scenarios, []}, entries)

  defp use_case({id, title, description, scenarios, workflow}, entries) do
    scenarios =
      Enum.map(scenarios, fn
        {id, expected} ->
          %{entry: Map.fetch!(entries, id), expected: expected}

        id ->
          entry = Map.fetch!(entries, id)
          %{entry: entry, expected: entry.description}
      end)

    %{id: id, title: title, description: description, scenarios: scenarios, workflow: workflow}
  end

  defp matching_use_cases(journey, words, kind) do
    for use_case <- journey.use_cases,
        context = [journey.id, journey.title, use_case.id, use_case.title],
        scenarios = Enum.filter(use_case.scenarios, &matches?(&1, context, words, kind)),
        scenarios != [] do
      %{use_case | scenarios: scenarios}
    end
  end

  defp matches?(scenario, context, words, kind) do
    entry = scenario.entry

    text =
      (context ++ [entry.id, entry.title, scenario.expected | entry[:packages] || []])
      |> Enum.join(" ")
      |> String.downcase()

    matches_kind?(entry, kind) and Enum.all?(words, &String.contains?(text, &1))
  end

  defp matches_kind?(_entry, nil), do: true
  defp matches_kind?(entry, "llm"), do: entry[:inference] in [:lab_settings, :fixture]
  defp matches_kind?(entry, "interactive"), do: Map.has_key?(entry, :live_view)
  defp matches_kind?(entry, kind), do: Atom.to_string(entry.kind) == kind
end
