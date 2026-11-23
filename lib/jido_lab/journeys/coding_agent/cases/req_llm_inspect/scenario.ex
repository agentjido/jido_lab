defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMInspect do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../workspace.ex",
      "../../fixtures/map_access.ex.txt",
      "../../fixtures/LICENSE.txt"
    ],
    definition: %{
      id: "req-llm-inspect",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "realm(:work"},
      summary: "List files, find a function, and read its source from a memory Realm.",
      packages: ~w(jido jido_realm),
      fixture: "Two-file ReqLLM snapshot in an isolated memory Realm"
    }

  @impl true
  def setup(_inputs), do: Workspace.start()

  @impl true
  def steps do
    query = "def get_raw"

    [
      %Step{
        label: "List the lib directory",
        signal: {"realm.file.list", %{realm: :work, path: "lib"}},
        observe: fn workspace, reply ->
          check_entries(workspace, reply, [
            %{path: "lib/req_llm", type: :directory},
            %{path: "lib/req_llm.ex", type: :file}
          ])
        end
      },
      %Step{
        label: "Find get_raw",
        signal: {"realm.file.search", %{realm: :work, path: "lib", query: query}},
        observe: &check_match(&1, &2, query)
      },
      %Step{
        label: "Read the matching source",
        signal: {"realm.file.read_revision", &read_input/1},
        observe: &check_source/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_entries(workspace, reply, expected) do
    entries = reply[:entries]

    with :ok <- expect(:directory_entries, entries, expected) do
      {:ok, workspace, [{"Entries", Enum.map_join(entries, "\n", & &1.path)}]}
    end
  end

  defp check_match(workspace, reply, query) do
    expected = %{matches: [Workspace.target()], truncated: false}

    with :ok <- expect(:search_result, Map.take(reply, [:matches, :truncated]), expected) do
      [path] = reply.matches
      {:ok, Map.put(workspace, :matched_path, path), [{"Search", query}, {"Match", path}]}
    end
  end

  defp read_input(workspace), do: %{realm: :work, path: workspace.matched_path}

  defp check_source(workspace, reply) do
    path = workspace.matched_path
    before = workspace.before[path]
    observed = Map.take(reply, [:content, :revision])

    with :ok <- expect(:read_result, observed, Map.take(before, [:content, :revision])),
         {:ok, after_read} <- Workspace.observe(workspace),
         :ok <- expect(:fixture_files, after_read, workspace.before) do
      {:ok, workspace,
       [
         {"File", path},
         {"Read revision", observed.revision},
         {"Source", observed.content},
         {"Fixture files", "Unchanged"}
       ]}
    end
  end

  defp expect(_field, value, value), do: :ok

  defp expect(field, actual, expected),
    do: {:error, {:unexpected_observation, field, expected, actual}}
end
