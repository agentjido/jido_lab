defmodule Jido.Lab.Catalog do
  @moduledoc "Discover runnable scenarios, planned examples, and archived source."

  @retired_ids %{"marketplace-counter" => "marketplace-demand"}

  def all do
    references = Jido.Lab.References.all()
    scenarios = scenarios()
    follow_ups = scenarios |> Enum.filter(& &1[:follow_up_to]) |> Enum.group_by(& &1.follow_up_to)
    predecessors = Enum.group_by(references, & &1.successor)

    (scenarios ++ references)
    |> Enum.map(fn entry ->
      Map.merge(entry, %{
        predecessors: Map.get(predecessors, entry.id, []),
        follow_ups: Map.get(follow_ups, entry.id, [])
      })
    end)
    |> Enum.sort_by(& &1.id)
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

  defp scenarios do
    for module <- scenario_modules(),
        match?(["Jido", "Lab" | _], Module.split(module)),
        Code.ensure_loaded?(module),
        function_exported?(module, :__lab_example__, 0) do
      definition = module.definition()
      %{summary: summary} = definition
      example = module.__lab_example__()

      %{fields: []}
      |> Map.merge(definition)
      |> Map.merge(example)
      |> Map.merge(%{description: summary, module: module})
    end
  end

  defp scenario_modules do
    if Application.get_env(:jido_lab, Jido.Lab.Web.Endpoint, [])[:code_reloader] do
      # Mix rewrites the application manifest when a reload adds or removes modules.
      path = Application.app_dir(:jido_lab, "ebin/jido_lab.app")
      {:ok, [{:application, :jido_lab, spec}]} = :file.consult(path)
      Keyword.fetch!(spec, :modules)
    else
      Application.spec(:jido_lab, :modules)
    end
  end
end
