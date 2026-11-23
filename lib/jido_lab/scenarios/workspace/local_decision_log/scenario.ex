defmodule Jido.Lab.LocalDecisionLog do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Realm

  @notes %{
    "01.txt" => "delivery=Tuesday\nreview=Lee",
    "02.txt" => "delivery=Thursday",
    "03.txt" => "review=Sam"
  }

  @transcript """
  Lee: We still have two open items.
  ACTION | Lee | 2026-12-01 | Send the revised drawing
  Proposal | Sam | 2026-12-02 | Move the review
  ACTION | Sam | 2026-12-03 | Confirm the review time
  """

  defmodule Agent do
    use Jido.Agent, name: "lab_local_decision_log", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:notes, profile: :files)
    end

    routes do
      signal_source("/lab/decision-log")

      route "lab.decision_log.build", as: :build do
        action %{}, context: context do
          Jido.Lab.LocalDecisionLog.write_log(context)
        end

        state(:unchanged)
        reply("lab.decision_log.built", from: output())
      end

      route "lab.decision_log.extract", as: :extract do
        action %{}, context: context do
          with {:ok, %{content: transcript}} <-
                 Jido.Realm.file(context, :notes, :read, "transcript.txt") do
            Jido.Lab.LocalDecisionLog.FollowUp.extract(transcript)
          end
        end

        state(:unchanged)
        reply("lab.decision_log.extracted", from: output())
      end

      route "lab.decision_log.propose", as: :propose do
        action input,
          schema: Jido.Joi.object(%{day: Jido.Joi.string()}),
          context: context do
          Jido.Lab.LocalDecisionLog.DecisionPolicy.propose(context, input)
        end

        state(:unchanged)
        reply("lab.decision_log.proposal", from: output())
      end

      route "lab.decision_log.revise", as: :revise do
        action input,
          schema: Jido.Joi.object(%{day: Jido.Joi.string(), source: Jido.Joi.string()}),
          context: context do
          Jido.Lab.LocalDecisionLog.DecisionPolicy.revise(context, input)
        end

        state(:unchanged)
        reply("lab.decision_log.revision", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "local-decision-log",
      primary_agent: %{
        module: Jido.Lab.LocalDecisionLog.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Read dated decisions, extract agreed tasks, and enforce an authorized revision.",
      packages: ~w(jido jido_realm),
      fixture: "Local and Memory file Realms with scripted evidence review"
    }
  end

  @impl true
  def setup(_input), do: {:ok, %{notes: @notes}}

  @impl true
  def steps do
    [
      {"Compare the Local and Memory decision logs", &compare/1},
      {"Extract agreed actions from a transcript", &extract_actions/1},
      {"Block a conflicting proposal until an authorized revision", &review_revision/1}
    ]
  end

  def build(notes, backend) do
    with_binding(backend, fn binding ->
      Runtime.with_agent(Agent, &run(&1, notes),
        plugin_runtime_options: [{Realm.Plugin, bindings: %{notes: binding}}]
      )
    end)
  end

  def actions(transcript) do
    with_binding(:memory, fn binding ->
      Runtime.with_agent(
        Agent,
        fn agent ->
          with :ok <- seed(agent, %{"transcript.txt" => transcript}) do
            call(agent, Agent.extract_signal!(%{}))
          end
        end,
        plugin_runtime_options: [{Realm.Plugin, bindings: %{notes: binding}}]
      )
    end)
  end

  def write_log(context) do
    with {:ok, _paths, decisions} <- read_decisions(context),
         text = Enum.sort(decisions) |> Enum.map_join("\n", &format_decision/1),
         {:ok, _} <- Realm.file(context, :notes, :create, "decisions.md", text) do
      {:ok, %{text: text}}
    end
  end

  def read_decisions(context) do
    with {:ok, %{entries: entries}} <- Realm.file(context, :notes, :list, "."),
         paths =
           for(
             %{type: :file, path: path} <- entries,
             Regex.match?(~r/^\d+\.txt$/, path),
             do: path
           ),
         paths = Enum.sort_by(paths, &{String.to_integer(Path.rootname(&1)), &1}),
         {:ok, decisions} <- read_notes(context, paths) do
      {:ok, paths, decisions}
    end
  end

  def exercise_revision(backend \\ :local) do
    with_binding(backend, fn binding ->
      Runtime.with_agent(Agent, &exercise_policy/1,
        plugin_runtime_options: [{Realm.Plugin, bindings: %{notes: binding}}]
      )
    end)
  end

  defp exercise_policy(agent) do
    proposal = Agent.propose_signal!(%{day: "Friday"})
    revision = Agent.revise_signal!(%{day: "Friday", source: "02.txt", approver: "Lee"})

    with :ok <- seed(agent, @notes),
         {:ok, %{status: :conflict} = blocked} <- call(agent, proposal),
         {:ok, %{status: :unauthorized}} <- call(agent, revision, decision_actor: "Sam"),
         {:ok, %{status: :conflict} = ^blocked} <- call(agent, proposal),
         {:ok, %{entries: entries}} <- file_signal(agent, :list, ".", %{}),
         files = Enum.sort(Enum.map(entries, & &1.path)),
         {:ok, %{status: :revised, source: path} = accepted} <-
           call(agent, revision, decision_actor: "Lee"),
         {:ok, %{status: :stale}} <- call(agent, revision, decision_actor: "Lee"),
         {:ok, %{status: :scheduled, source: ^path}} <- call(agent, proposal),
         {:ok, %{content: previous}} <- file_signal(agent, :read, "02.txt", %{}),
         {:ok, %{content: revised}} <- file_signal(agent, :read, path, %{}),
         {:ok, %{content: dispatch}} <- file_signal(agent, :read, "dispatch.md", %{}),
         {:ok, %{entries: final_entries}} <- file_signal(agent, :list, ".", %{}) do
      {:ok,
       %{
         blocked: blocked,
         files: files,
         final_files: Enum.sort(Enum.map(final_entries, & &1.path)),
         accepted: accepted,
         previous: previous,
         revised: revised,
         dispatch: dispatch
       }}
    else
      other -> {:error, {:unexpected_decision_policy, other}}
    end
  end

  defp read_notes(context, paths) do
    Enum.reduce_while(paths, {:ok, %{}}, fn path, {:ok, decisions} ->
      with {:ok, %{content: text}} <- Realm.file(context, :notes, :read, path),
           {:ok, decisions} <- parse_note(text, path, decisions) do
        {:cont, {:ok, decisions}}
      else
        error -> {:halt, error}
      end
    end)
  end

  defp parse_note(text, path, decisions) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reduce_while({:ok, decisions}, fn line, {:ok, acc} ->
      case String.split(line, "=", parts: 2) do
        [topic, decision] when topic != "" and decision != "" ->
          {:cont, {:ok, Map.put(acc, topic, {decision, path})}}

        _ ->
          {:halt, {:error, Jido.Error.execution_error("Expected topic=value", note: path)}}
      end
    end)
  end

  defp format_decision({topic, {value, path}}), do: "#{topic}: #{value} (#{path})"

  defp run(agent, notes) do
    with :ok <- seed(agent, notes),
         {:ok, %{text: text}} <- call(agent, Agent.build_signal!(%{})),
         {:ok, %{content: ^text}} <- file_signal(agent, :read, "decisions.md", %{}) do
      {:ok, text}
    else
      {:ok, unexpected} -> {:error, {:unexpected_realm_result, unexpected}}
      {:error, _} = error -> error
    end
  end

  defp seed(agent, notes) do
    Enum.reduce_while(notes, :ok, fn {path, content}, :ok ->
      case file_signal(agent, :create, path, %{content: content}) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp file_signal(agent, operation, path, data) do
    signal =
      Jido.Signal.new!("realm.file.#{operation}", Map.merge(data, %{realm: :notes, path: path}),
        source: "/lab/decision-log"
      )

    call(agent, signal)
  end

  defp call(agent, signal, context \\ []) do
    case Jido.AgentServer.call(agent, signal, context: Map.new(context)) do
      {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp with_binding(:memory, fun) do
    with {:ok, store} <- Realm.Memory.start_link([]) do
      try do
        fun.(backend: {Realm.Memory, store})
      after
        GenServer.stop(store)
      end
    end
  end

  defp with_binding(:local, fun) do
    root = Path.join(System.tmp_dir!(), "lab-decision-log-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        fun.(root: root)
      after
        File.rm_rf(root)
      end
    end
  end

  defp compare(%{notes: notes} = state) do
    with {:ok, local} <- build(notes, :local),
         {:ok, ^local} <- build(notes, :memory),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that each decision cites its latest source and the two files agree.",
             %{local: local, memory: local},
             "Both Realms show the latest decisions and their sources."
           ) do
      {:ok, state, [{"Decision log", local}, {"Scripted model review", review}]}
    else
      {:ok, _other} -> {:error, :different_backend_results}
      {:error, _} = error -> error
    end
  end

  defp extract_actions(state) do
    with {:ok, %{actions: actions}} <- actions(@transcript),
         {:ok, review} <-
           ScriptedReview.run(
             "Check each agreed task has its owner and due date. Exclude the proposed change.",
             actions,
             "Both agreed tasks retain their owners and dates. The proposal stays out."
           ) do
      list = Enum.map_join(actions, "\n", &"#{&1.owner} | #{&1.due} | #{&1.task}")
      {:ok, state, [{"Follow-up list", list}, {"Scripted model review", review}]}
    end
  end

  defp review_revision(state) do
    with {:ok, %{blocked: blocked, accepted: accepted, dispatch: dispatch} = evidence} <-
           exercise_revision(),
         {:ok, summary} <-
           ScriptedReview.run(
             "Check the seeded decision, the approved revision, and the scheduled delivery.",
             evidence,
             "The delivery changed after the authorized revision."
           ) do
      {:ok, state,
       [
         {"Blocked proposal",
          "#{blocked.proposed} conflicts with #{blocked.current} (#{blocked.source})"},
         {"Authorized revision", "#{accepted.day} (#{accepted.source})"},
         {"Scheduled delivery", dispatch},
         {"Scripted model review", summary}
       ]}
    end
  end
end
