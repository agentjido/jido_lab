defmodule JidoLab.Scenarios.CompleteSkillPackage do
  use JidoLab.Scenario,
    sources: [
      "../../../spikes/jido_work/shared/skill_package.ex",
      "../../../priv/spike_skills/jido/references/commands.md",
      "../../../priv/spike_skills/tutor/references/curriculum.md"
    ]

  alias Jido.AI.Skill
  alias JidoWork.SkillPackage, as: Package

  @references %{"jido" => "references/commands.md", "tutor" => "references/curriculum.md"}

  @impl true
  def definition do
    %{
      id: "workspace-skill-package",
      packages: ~w(jido_ai),
      chapter: "Workspace",
      group: "Jido Work",
      title: "Load a complete skill package",
      description: "Inspect the bundled Jido or Tutor skill and read one reference.",
      guide: """
      Jido loads the root instructions first. The shared Jido Work loader then lists
      the package resources and opens one reference. The last step checks that the
      resource loader refuses a path outside the selected package.
      """,
      fields: [%{id: "skill", label: "Skill package", default: "jido", choices: ~w(jido tutor)}]
    }
  end

  @impl true
  def setup(%{"skill" => name}) do
    {:ok, %{name: name, roots: [Application.app_dir(:jido_lab, "priv/spike_skills")]}}
  end

  @impl true
  def steps do
    [
      {"Load the skill root", &load_root/1},
      {"Read the reference", &read_reference/1},
      {"Check the path boundary", &check_boundary/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp load_root(state) do
    with {:ok, skill} <- Skill.load(state.roots, state.name),
         {:ok, resources} <- Package.resource_manifest(state.roots, state.name) do
      {:ok, Map.put(state, :resources, resources),
       [
         {"Skill", skill.name},
         {"Root instructions", "#{byte_size(skill.instructions)} bytes"},
         {"Resources", to_string(length(resources))}
       ]}
    end
  end

  defp read_reference(state) do
    reference = Map.fetch!(@references, state.name)

    with %{path: ^reference, bytes: bytes} <- Enum.find(state.resources, &(&1.path == reference)),
         {:ok, %{bytes: ^bytes, content: content}} <-
           Package.load_resource(state.roots, state.name, reference) do
      {:ok, state,
       [
         {"Resource", reference},
         {"Bytes", to_string(bytes)},
         {"Excerpt", String.slice(content, 0, 600)}
       ]}
    else
      nil -> {:error, {:missing_skill_reference, reference}}
      {:ok, _resource} -> {:error, {:changed_skill_reference, reference}}
      {:error, _reason} = error -> error
    end
  end

  defp check_boundary(state) do
    case Package.load_resource(state.roots, state.name, "../SKILL.md") do
      {:error, :path_traversal_rejected} ->
        {:ok, state, [{"Check", "Path outside the skill package refused."}]}

      result ->
        {:error, {:unexpected_path_check, result}}
    end
  end
end
