defmodule Jido.Lab.CompleteSkillPackage do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../../../../../spikes/jido_work/shared/skill_package.ex",
      "../../../../../../priv/spike_skills/jido/references/commands.md",
      "../../../../../../priv/spike_skills/tutor/references/curriculum.md"
    ]

  alias Jido.Lab.Journeys.WorkspaceWork.Agent

  alias Jido.Lab.Runtime

  @references %{"jido" => "references/commands.md", "tutor" => "references/curriculum.md"}

  @impl true
  def definition do
    %{
      id: "workspace-skill-package",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.skill.load")},
      packages: ~w(jido_ai),
      summary: "Inspect the bundled Jido or Tutor skill and read one reference.",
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

  defp load_root(state) do
    signal = Agent.load_signal!(%{name: state.name})

    with {:ok, %{skill: skill, resources: resources}} <- call(state, signal) do
      {:ok, Map.put(state, :resources, resources),
       [
         {"Input signal", signal.type},
         {"Skill", skill.name},
         {"Root instructions", "#{byte_size(skill.instructions)} bytes"},
         {"Resources", to_string(length(resources))}
       ]}
    end
  end

  defp read_reference(state) do
    reference = Map.fetch!(@references, state.name)
    signal = Agent.read_reference_signal!(%{name: state.name, path: reference})

    with %{path: ^reference, bytes: bytes} <- Enum.find(state.resources, &(&1.path == reference)),
         {:ok, %{decision: :read, resource: %{bytes: ^bytes, content: content}}} <-
           call(state, signal) do
      {:ok, state,
       [
         {"Input signal", signal.type},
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
    signal = Agent.read_reference_signal!(%{name: state.name, path: "../SKILL.md"})

    case call(state, signal) do
      {:ok, %{decision: :outside_package}} ->
        {:ok, state,
         [{"Input signal", signal.type}, {"Check", "Path outside the skill package refused."}]}

      result ->
        {:error, {:unexpected_path_check, result}}
    end
  end

  defp call(state, signal) do
    Agent.with_fixture(fn agent ->
      Runtime.call(agent, signal, context: %{roots: state.roots})
    end)
  end
end
