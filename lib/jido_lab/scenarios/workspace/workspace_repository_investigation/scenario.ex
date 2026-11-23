defmodule Jido.Lab.WorkspaceRepositoryInvestigation do
  use Jido.Lab.Scenario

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

  defmodule Agent do
    use Jido.Agent, name: "lab_workspace_repository_investigation", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:repo, profile: :files)
    end

    routes do
      signal_source("/lab/repository-investigation")

      route "lab.repository_investigation.locate", as: :locate do
        action %{function: function},
          schema: Jido.Joi.object(%{function: Jido.Joi.string()}),
          context: context do
          Jido.Lab.WorkspaceRepositoryInvestigation.locate(context, function)
        end

        state(:unchanged)
        reply("lab.repository_investigation.located", from: output())
      end

      route "lab.repository_investigation.release_notes", as: :release_notes do
        action %{}, context: context do
          with {:ok, %{content: diff}} <- Jido.Realm.file(context, :repo, :read, "changes.diff") do
            {:ok, %{notes: Jido.Lab.WorkspaceRepositoryInvestigation.usage_changes(diff)}}
          end
        end

        state(:unchanged)
        reply("lab.repository_investigation.release_notes_written", from: output())
      end

      route "lab.repository_investigation.search", as: :search do
        action %{query: query},
          schema: Jido.Joi.object(%{query: Jido.Joi.string()}),
          context: context do
          Jido.Lab.WorkspaceRepositoryInvestigation.search(context, query)
        end

        state(:unchanged)
        reply("lab.repository_investigation.search_results", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "workspace-repository-investigation",
      primary_agent: %{
        module: Jido.Lab.WorkspaceRepositoryInvestigation.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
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

  def search(context, query) do
    with {:ok, %{matches: paths, truncated: false}} <-
           Realm.file(context, :repo, :search, ".", {query, 20}) do
      paths
      |> Enum.filter(&(Path.extname(&1) == ".md"))
      |> Enum.sort()
      |> Enum.reduce_while({:ok, %{matches: []}}, fn path, {:ok, result} ->
        case Realm.file(context, :repo, :read, path) do
          {:ok, %{content: text}} ->
            lines =
              for {excerpt, line} <- Enum.with_index(String.split(text, "\n"), 1),
                  String.contains?(excerpt, query) do
                %{path: path, line: line, excerpt: excerpt}
              end

            {:cont, {:ok, %{matches: result.matches ++ lines}}}

          {:error, _} = error ->
            {:halt, error}
        end
      end)
    else
      {:ok, %{truncated: true}} ->
        {:error, Jido.Error.execution_error("Guide search limit reached")}

      {:error, _} = error ->
        error
    end
  end

  def locate(context, name) do
    with {:ok, %{entries: entries}} <- Realm.file(context, :repo, :list, ".") do
      sources = for %{type: :file, path: path} <- entries, Path.extname(path) == ".ex", do: path

      sources
      |> Enum.reduce_while({:ok, []}, fn path, {:ok, matches} ->
        case Realm.file(context, :repo, :read, path) do
          {:ok, %{content: source}} ->
            {:cont, {:ok, function_locations(source, path, name) ++ matches}}

          {:error, _} = error ->
            {:halt, error}
        end
      end)
      |> case do
        {:ok, [location]} ->
          {:ok, location}

        {:ok, _} ->
          {:error, Jido.Error.execution_error("Expected one exported function", function: name)}

        {:error, _} = error ->
          error
      end
    end
  end

  defp function_locations(source, path, name) do
    for {line, number} <- Enum.with_index(String.split(source, "\n"), 1),
        [^name] <- [
          Regex.run(~r/^\s*def ([a-z_][\w!?]*)(?=\s|\(|,)/, line, capture: :all_but_first)
        ] do
      %{function: name, path: path, line: number}
    end
  end

  def usage_changes(diff) do
    diff
    |> String.split("\n")
    |> Enum.map_reduce(false, fn
      "+++ b/docs/usage.md", _ -> {nil, true}
      "diff --git " <> _, _ -> {nil, false}
      "+- " <> entry, true -> {entry, true}
      _, usage -> {nil, usage}
    end)
    |> elem(0)
    |> Enum.reject(&is_nil/1)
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
