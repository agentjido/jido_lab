defmodule Jido.Lab.SourceIndex do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../source_index.ex", "../../../../workspace.ex"]

  alias Jido.Lab.Journeys.ResearchAndAnalysis.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.Lab.Workspace, as: LabWorkspace
  alias Jido.Lab.Runtime

  @fixtures [
    {"/listing.ex", "defmodule Listing do\nend\n", :Listing},
    {"/project.ex", "defmodule Project do\nend\n", :Project}
  ]

  @impl true
  def definition do
    %{
      id: "workspace-source-index",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.source_index.build")},
      packages: ~w(jido jido_realm jido_vfs),
      summary: "Read a small code corpus and save a module index as a workspace artifact.",
      fields: [
        %{
          id: "scope",
          label: "Include",
          default: "all files",
          choices: ["all files", "listing only"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"scope" => scope}) do
    with {:ok, workspace} <- Realm.open(policy: :full_access) do
      case Enum.reduce_while(@fixtures, :ok, fn {path, source, _}, :ok ->
             case Realm.write(workspace, path, source) do
               :ok -> {:cont, :ok}
               error -> {:halt, error}
             end
           end) do
        :ok ->
          {:ok, %{workspace: workspace, scope: scope}}

        error ->
          Realm.close(workspace)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      {"List fixture source", &list/1},
      {"Build the module index", &index/1},
      {"Read back the index", &verify/1}
    ]
  end

  @impl true
  def commands, do: [{"list", "List files", &list/1}]

  @impl true
  defdelegate close(state), to: LabWorkspace

  defp list(state) do
    with {:ok, entries} <- Realm.list(state.workspace) do
      {:ok, state, [{"Paths", Enum.map_join(entries, "\n", & &1.path)}]}
    end
  end

  defp index(state) do
    signal = Agent.build_signal!(%{scope: state.scope})

    with {:ok, %{content: content}} <-
           Agent.with_fixture(fn agent ->
             Runtime.call(agent, signal, context: %{workspace: state.workspace})
           end) do
      {:ok, state, [{"Input signal", signal.type}, {"Index rows", content}]}
    end
  end

  defp verify(state) do
    fixtures = if state.scope == "listing only", do: Enum.take(@fixtures, 1), else: @fixtures
    expected = Enum.map_join(fixtures, "\n", fn {path, _, name} -> "#{name} #{path}" end)

    case Realm.read(state.workspace, "/module-index.txt") do
      {:ok, ^expected} -> {:ok, state, [{"Module index", expected}]}
      result -> {:error, {:unexpected_index, result}}
    end
  end
end
