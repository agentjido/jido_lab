defmodule Jido.Lab.WorkspaceRepositoryInvestigation do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../repository.ex"]

  alias Jido.Lab.Journeys.ResearchAndAnalysis.Agent

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Realm

  @source_files %{
    "reports.ex" => """
    defmodule Reports do
      def preview_title(title), do: "Preview: " <> title
      defp format_line(line), do: String.trim(line)
    end
    """,
    "inventory.ex" => """
    defmodule Inventory do
      @moduledoc false

      def empty_notice(), do: "No items"
    end
    """,
    "reports.md" =>
      "# Reports\nCSV export puts report rows in a file.\nPreview changes before sending.",
    "jobs.md" =>
      "# Jobs\nSchedule a job during office hours.\nAsk a worker to prepare the CSV export."
  }

  @diff """
  diff --git a/docs/usage.md b/docs/usage.md
  --- a/docs/usage.md
  +++ b/docs/usage.md
  @@ -1,2 +1,3 @@
   # Reports
  -- Export reports as plain text.
  +- Export reports as CSV.
  +- Preview a report before sending it.
  diff --git a/lib/reports.ex b/lib/reports.ex
  --- a/lib/reports.ex
  +++ b/lib/reports.ex
  @@ -4,1 +4,1 @@
  -    Logger.debug("export")
  +    Logger.debug("CSV export")
  """

  @impl true
  def definition do
    %{
      id: "workspace-repository-investigation",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.repository_investigation.locate")
      },
      summary: "Find cited source and guide evidence, and draft release notes from a local diff.",
      packages: ~w(jido jido_realm),
      fixture: "Local Elixir corpus, unified diff, and scripted evidence review",
      follow_up_to: "workspace-source-index"
    }
  end

  @impl true
  def steps do
    [
      {"Find two exported functions in the repository", &prove_guide/1},
      {"Summarize user-visible changes from the diff", &prove_changelog/1},
      {"Search the local guides and check their citations", &prove_search/1}
    ]
  end

  def exercise_guide(names) do
    with_repository(fn agent ->
      Enum.reduce_while(names, {:ok, []}, fn name, {:ok, citations} ->
        case call(agent, Agent.locate_signal!(%{function: name})) do
          {:ok, citation} -> {:cont, {:ok, [citation | citations]}}
          {:error, _} = error -> {:halt, error}
        end
      end)
      |> case do
        {:ok, citations} -> {:ok, Enum.reverse(citations)}
        {:error, _} = error -> error
      end
    end)
  end

  def exercise_search(query) do
    with_repository(&call(&1, Agent.search_signal!(%{query: query})))
  end

  defp with_repository(run) do
    root = Path.join(System.tmp_dir!(), "lab-repository-guide-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        Runtime.with_agent(
          Agent,
          fn agent ->
            with :ok <- seed(agent) do
              run.(agent)
            end
          end,
          plugin_runtime_options: [{Realm.Plugin, bindings: %{repo: [root: root]}}]
        )
      after
        File.rm_rf(root)
      end
    end
  end

  defp seed(agent) do
    Enum.reduce_while(Map.put(@source_files, "changes.diff", @diff), :ok, fn {path, content},
                                                                             :ok ->
      signal =
        Jido.Signal.new!("realm.file.create", %{realm: :repo, path: path, content: content},
          source: "/lab/repository-investigation"
        )

      case call(agent, signal) do
        {:ok, _file} -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp call(agent, signal) do
    case Jido.AgentServer.call(agent, signal) do
      {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp prove_guide(state) do
    with {:ok, citations} <- exercise_guide(["preview_title", "empty_notice"]),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that both answers cite the source file and line.",
             citations,
             "Both answers cite their function definitions."
           ) do
      text =
        Enum.map_join(citations, "\n", &"#{&1.function} is defined at #{&1.path}:#{&1.line}.")

      {:ok, state, [{"Source answers", text}, {"Scripted model review", review}]}
    end
  end

  defp prove_changelog(state) do
    with {:ok, %{notes: notes}} <- with_repository(&call(&1, Agent.release_notes_signal!(%{}))),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the changelog covers both added user-visible changes in the usage guide.",
             notes,
             "The changelog includes the CSV export and report preview."
           ) do
      {:ok, state,
       [{"Changelog", Enum.map_join(notes, "\n", &"- #{&1}")}, {"Scripted model review", review}]}
    end
  end

  defp prove_search(state) do
    expected = [{"jobs.md", 3}, {"reports.md", 2}]

    with {:ok, %{matches: matches}} <- exercise_search("CSV export"),
         {:ok, review} <-
           ScriptedReview.run(
             "Check both matching guides have the exact line for CSV export.",
             matches,
             "The search returns both expected guides with citations."
           ) do
      citations = Enum.map(matches, &{&1.path, &1.line})
      recalled = Enum.count(expected, &(&1 in citations))
      accurate = Enum.count(citations, &(&1 in expected))
      results = Enum.map_join(matches, "\n", &"#{&1.path}:#{&1.line} | #{&1.excerpt}")

      {:ok, state,
       [
         {"Guide results", results},
         {"Recall", "#{recalled}/#{length(expected)}"},
         {"Citation accuracy", "#{accurate}/#{length(citations)}"},
         {"Scripted model review", review}
       ]}
    end
  end
end
