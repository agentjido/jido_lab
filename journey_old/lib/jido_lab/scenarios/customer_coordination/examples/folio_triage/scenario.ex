defmodule Jido.Lab.FolioTriage do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../work_items.ex"]

  alias Jido.Lab.FolioTriage.{Item, Project}
  alias Jido.Lab.Runtime
  alias Jido.Lab.Journeys.CustomerCoordination.Agent

  @impl true
  def definition do
    %{
      id: "ash-folio",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.folio.triage")},
      packages: ~w(ash ash_jido jido),
      summary:
        "Use a generated AshJido action to assign an item, then read the Ash relationship.",
      fields: [%{id: "title", label: "Inbox item", default: "Review the spring catalog"}]
    }
  end

  @impl true
  def setup(%{"title" => title}) do
    with {:ok, project} <- Ash.create(Project, %{title: "Catalog refresh"}) do
      case Ash.create(Item, %{title: title}) do
        {:ok, item} ->
          {:ok, %{project: project, item: item}}

        {:error, _} = error ->
          Ash.destroy(project)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      {"Check the inbox item", &check_inbox/1},
      {"Run the generated triage action", &triage/1},
      {"Verify the project relationship", &verify/1}
    ]
  end

  @impl true
  def close(state) do
    item_result = Ash.destroy(state.item)
    project_result = Ash.destroy(state.project)
    with :ok <- item_result, do: project_result
  end

  defp check_inbox(state) do
    case Ash.get(Item, state.item.id) do
      {:ok, %{project_id: nil, title: title}} -> {:ok, state, [{"Unassigned item", title}]}
      result -> {:error, {:expected_unassigned_item, result}}
    end
  end

  defp triage(state) do
    project_id = state.project.id
    signal = Agent.triage_signal!(%{id: state.item.id, project_id: project_id})

    case Runtime.with_agent(Agent, &Runtime.call(&1, signal)) do
      {:ok, %{result: %{project_id: ^project_id}}} ->
        {:ok, state, [{"Input signal", signal.type}, {"Assigned project", state.project.title}]}

      result ->
        {:error, {:unexpected_triage_result, result}}
    end
  end

  defp verify(state) do
    item_id = state.item.id

    case Ash.get(Project, state.project.id, load: [:items]) do
      {:ok, %{items: [%{id: ^item_id, title: title}]}} ->
        {:ok, state, [{"Project", state.project.title}, {"Project item", title}]}

      result ->
        {:error, {:unexpected_project_relationship, result}}
    end
  end
end
