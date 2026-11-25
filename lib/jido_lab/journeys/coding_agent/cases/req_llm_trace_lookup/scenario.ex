defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookup do
  alias Jido.{AgentServer, Thread}
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step
  alias __MODULE__.{ModelFixture, OfflineFixture}

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../workspace.ex",
      "../../fixtures/map_access.ex.txt"
    ],
    definition: %{
      id: "req-llm-trace-lookup",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: "reasoning Jido.AI.Reasoning.ReAct"
      },
      summary: "Use the coding agent to explain the nil and false branches in get_raw/3.",
      packages: ~w(jido jido_realm req_llm),
      inference: :lab_settings,
      fixture: "Read-only memory Realm with ReqLLM source"
    }

  @impl true
  def setup(_inputs) do
    with {:ok, workspace} <- Workspace.start(grants: [:read]) do
      {:ok, Map.merge(workspace, Workspace.inference(ModelFixture))}
    end
  end

  @impl true
  def steps do
    question = """
    Call grep once with query "def get_raw", then call read once on the matching
    source file. Cite the nil and false branches in the atom-key clause.
    Return JSON without Markdown fences with file, nil_line, false_line,
    nil_result ("string key or default"), and false_result ("default").
    Use line numbers from the source. Make no edits.
    """

    [
      %Step{
        label: "Trace the atom-key fallbacks",
        signal:
          {"jido.ai.request", &Agent.request_signal!(Map.put(&1.request, :input, question))},
        call_options: & &1.call_options,
        observe: &check_citations/2
      },
      %Step{
        label: "Keep a failed request out of subsequent context",
        signal:
          Agent.request_signal!(%{input: "Inspect the source when inference is unavailable"}),
        call_options: Workspace.inference_options(OfflineFixture),
        observe: &check_failed_request/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_citations(
         workspace,
         %{
           status: :completed,
           output: output,
           tool_calls: 2,
           request_id: request,
           thread_id: thread
         }
       )
       when is_binary(output) do
    path = Workspace.target()
    lines = String.split(workspace.before[path].content, "\n")

    with {:ok,
          %{
            "file" => ^path,
            "nil_line" => nil_line,
            "false_line" => false_line,
            "nil_result" => "string key or default",
            "false_result" => "default"
          }} <- Jason.decode(output),
         true <- cites?(lines, nil_line, "nil -> Map.get(map, Atom.to_string(key), default)"),
         true <- cites?(lines, false_line, "value -> value || default"),
         {:ok, call_ids} <- observed_tool_exchanges(workspace.agent, thread, request, path),
         :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace,
       [
         {"Inference", workspace.inference},
         {"Source", path},
         {"Nil fallback", "Line #{nil_line}: string key or default"},
         {"False fallback", "Line #{false_line}: default"},
         {"Thread ID", thread},
         {"Recorded tool call IDs", call_ids},
         {"Fixture files", "Unchanged"}
       ]}
    else
      {:error, _} = error -> error
      _ -> {:error, :incorrect_source_citations}
    end
  end

  defp check_citations(_workspace, reply), do: {:error, {:unexpected_ai_reply, reply}}

  defp check_failed_request(
         workspace,
         %{status: status, request_id: request, thread_id: thread, reason_code: code}
       )
       when status != :completed do
    encoded_status = to_string(status)
    encoded_code = to_string(code)

    with %{agent: %{state: %{session: %{thread: %{id: ^thread} = saved} = session}}} <-
           AgentServer.snapshot(workspace.agent),
         %{payload: %{"status" => ^encoded_status, "reason_code" => ^encoded_code}} <-
           Enum.find(Thread.to_list(saved), fn entry ->
             entry.kind == :ai_request_outcome and entry.refs[:request_id] == request
           end),
         {:ok, %{entries: entries, decisions: decisions}} <- Projection.explain(session, %{}),
         [%{state: :excluded, reason: :request_not_completed}] <-
           Enum.filter(decisions, &(&1.refs[:request_id] == request)),
         true <- Enum.any?(entries, &(&1.message.role == :tool)),
         :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace,
       [{"Failed request", request}, {"Context decision", "Excluded"}, {"Reason", code}]}
    else
      result -> {:error, {:unexpected_failed_request, result}}
    end
  end

  defp check_failed_request(_workspace, reply), do: {:error, {:unexpected_ai_reply, reply}}

  defp observed_tool_exchanges(agent, thread, request, path) do
    with %{agent: %{state: %{session: %{thread: %{id: ^thread}} = session}}} <-
           AgentServer.snapshot(agent),
         {:ok, %{entries: entries}} <- Projection.explain(session, %{}),
         [
           %{
             role: :assistant,
             tool_calls: [%{id: grep, name: "grep", arguments: %{"query" => "def get_raw"}}]
           },
           %{role: :tool, name: "grep", tool_call_id: grep_result},
           %{
             role: :assistant,
             tool_calls: [%{id: read, name: "read", arguments: %{"path" => ^path}}]
           },
           %{role: :tool, name: "read", tool_call_id: read_result}
         ] <- recorded_tools(entries, request),
         true <- is_binary(grep) and is_binary(read) and grep != read,
         true <- grep == grep_result and read == read_result do
      {:ok, [grep, read]}
    else
      _ -> {:error, :missing_committed_tool_exchanges}
    end
  end

  defp recorded_tools(entries, request) do
    for %{refs: %{request_id: ^request}, message: message} <- entries,
        message.role == :tool or message.tool_calls != [],
        do: message
  end

  defp cites?(lines, number, text) when is_integer(number) and number > 0 do
    lines |> Enum.at(number - 1, "") |> String.trim() == text
  end

  defp cites?(_lines, _number, _text), do: false

  defmodule OfflineFixture do
    @moduledoc false
    use Jido.Lab.Inference.Fixture

    defp reply(_message), do: {:error, :fixture_inference_unavailable}
  end

  defmodule ModelFixture do
    @moduledoc false
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user}), do: {:tool, "grep", %{query: "def get_raw"}}

    defp reply(%{name: "grep", content: [%{text: text}]}) do
      case Jason.decode(text) do
        {:ok, %{"matches" => [%{"path" => path} | _]}} -> {:tool, "read", %{path: path}}
        _ -> {:error, :expected_search_match}
      end
    end

    defp reply(%{name: "read", content: [%{text: text}]}) do
      with {:ok, %{"path" => path, "content" => content}} <- Jason.decode(text),
           lines = String.split(content, "\n"),
           nil_index when is_integer(nil_index) <-
             Enum.find_index(
               lines,
               &String.contains?(&1, "nil -> Map.get(map, Atom.to_string(key), default)")
             ),
           false_index when is_integer(false_index) <-
             Enum.find_index(lines, &String.contains?(&1, "value -> value || default")) do
        {:text,
         Jason.encode!(%{
           file: path,
           nil_line: nil_index + 1,
           false_line: false_index + 1,
           nil_result: "string key or default",
           false_result: "default"
         })}
      else
        _ -> {:error, :expected_lookup_source}
      end
    end

    defp reply(_message), do: {:error, :unexpected_fixture_turn}
  end
end
