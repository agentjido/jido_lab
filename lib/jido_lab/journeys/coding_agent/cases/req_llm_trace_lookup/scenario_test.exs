defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookupVerification do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Thread}
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookup, as: Scenario
  alias __MODULE__.StreamFixture

  @tag :lab_verification
  test "trace reqllm key lookup" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Nil fallback"] =~ "string key or default"
    assert evidence["False fallback"] =~ "default"
    assert is_binary(evidence["Thread ID"])
    assert [grep, read] = evidence["Recorded tool call IDs"]
    assert is_binary(grep) and is_binary(read) and grep != read
    assert evidence["Fixture files"] == "Unchanged"
    assert evidence["Context decision"] == "Excluded"
    assert is_binary(evidence["Failed request"])
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "correlates split tool arguments and a dropped stream with one Thread request" do
    assert {:ok, workspace} = Workspace.start(grants: [:read])

    try do
      verify_stream(workspace)
    after
      Workspace.close(workspace)
    end
  end

  defp verify_stream(workspace) do
    path = Workspace.target()

    context = %{
      jido_ai_inference_client: StreamFixture,
      jido_ai_dispatch: {:pid, target: self()}
    }

    signal = Agent.request_signal!(%{input: "Read #{path}", stream: true})

    assert {:ok, %{status: :failed, request_id: request, thread_id: thread}} =
             Runtime.call(workspace.agent, signal, context: context, timeout: 30_000)

    assert_receive {:signal, %{type: "jido.ai.model.stream.started", data: first}}
    assert first.request_id == request
    assert first.thread_id == thread
    assert first.model_call == 1

    assert_receive {:signal, %{type: "jido.ai.model.stream.chunk", data: call}}
    assert call.chunk.name == "read"
    assert call.chunk.metadata.id == "stream-read"

    assert_receive {:signal, %{type: "jido.ai.model.stream.chunk", data: arguments_start}}
    assert_receive {:signal, %{type: "jido.ai.model.stream.chunk", data: arguments_end}}

    fragments =
      Enum.map([arguments_start, arguments_end], fn event ->
        assert %{tool_call_args: %{index: 0, fragment: fragment}} = event.chunk.metadata
        fragment
      end)

    assert Jason.decode!(Enum.join(fragments)) == %{"path" => path}
    assert_receive {:signal, %{type: "jido.ai.model.stream.completed", data: complete}}
    assert complete.outcome == :tool_calls

    for event <- [call, arguments_start, arguments_end, complete] do
      assert correlation(event) == correlation(first)
      assert event.stream_id == first.stream_id
    end

    assert Enum.map([call, arguments_start, arguments_end, complete], & &1.sequence) ==
             [1, 2, 3, 4]

    assert_receive {:signal, %{type: "jido.ai.model.stream.started", data: second}}
    assert_receive {:signal, %{type: "jido.ai.model.stream.chunk", data: partial}}
    assert_receive {:signal, %{type: "jido.ai.model.stream.failed", data: failed}}
    assert second.stream_id != first.stream_id
    assert second.model_call == 2
    assert partial.chunk.text == "Incomplete answer"
    assert failed.sequence == 2
    assert failed.reason =~ "fixture connection closed"

    for event <- [second, partial, failed] do
      assert correlation(event) == correlation(first)
      assert event.stream_id == second.stream_id
    end

    refute_received {:signal, %{type: "jido.ai.model.stream.completed"}}

    assert %{agent: %{state: %{session: %{thread: %{id: ^thread} = saved} = session}}} =
             AgentServer.snapshot(workspace.agent)

    entries = Enum.filter(Thread.to_list(saved), &(&1.refs[:request_id] == request))

    assert [%{payload: %{"tool_name" => "read", "status" => "ok"}}] =
             Enum.filter(entries, &(&1.kind == :ai_tool_attempt))

    assert Enum.any?(
             entries,
             &(&1.kind == :ai_request_outcome and &1.payload["status"] == "failed")
           )

    assert {:ok, %{entries: context_entries, decisions: decisions}} =
             Projection.explain(session, %{})

    assert Enum.any?(decisions, fn decision ->
             decision.refs[:request_id] == request and decision.state == :excluded and
               decision.reason == :request_not_completed
           end)

    refute Enum.any?(context_entries, &(&1.refs[:request_id] == request))
    assert :ok = Workspace.check_unchanged(workspace)
  end

  defp correlation(event), do: Map.take(event, [:request_id, :run_id, :session_id, :thread_id])

  defmodule StreamFixture do
    use Jido.Lab.Inference.Fixture

    alias ReqLLM.{Cache, Context, Response}
    alias ReqLLM.Providers.LMStudio

    @impl true
    def stream_text(model, context, _opts) do
      record = ReqLLM.model!(model)

      with {:ok, chunks, finish_reason} <- chunks(List.last(context.messages), record) do
        response = %Response{
          id: Jido.Id.uuid7(),
          context: Context.append(context, Context.assistant("")),
          model: record,
          finish_reason: finish_reason
        }

        stream = Cache.stream_response(response, record, context)
        {:ok, %{stream | stream: chunks}}
      end
    end

    defp chunks(%{role: :user}, model) do
      deltas = [
        %{
          "index" => 0,
          "id" => "stream-read",
          "type" => "function",
          "function" => %{"name" => "read"}
        },
        %{"index" => 0, "function" => %{"arguments" => ~s({"path":)}},
        %{"index" => 0, "function" => %{"arguments" => Jason.encode!(Workspace.target()) <> "}"}}
      ]

      chunks =
        Enum.flat_map(deltas, fn delta ->
          LMStudio.decode_stream_event(
            %{data: %{"choices" => [%{"delta" => %{"tool_calls" => [delta]}}]}},
            model
          )
        end)

      {:ok, chunks, :tool_calls}
    end

    defp chunks(
           %{role: :tool, name: "read", tool_call_id: "stream-read", content: [%{text: text}]},
           _model
         ) do
      path = Workspace.target()

      with {:ok, %{"path" => ^path, "content" => content}} <- Jason.decode(text),
           true <- content == Workspace.baseline_source() do
        chunks =
          Stream.map([ReqLLM.StreamChunk.text("Incomplete answer"), :closed], fn
            :closed ->
              raise ReqLLM.Error.API.Stream, reason: "fixture connection closed", cause: :closed

            chunk ->
              chunk
          end)

        {:ok, chunks, :stop}
      else
        _ -> {:error, :expected_exact_realm_tool_result}
      end
    end

    defp chunks(_message, _model), do: {:error, :unexpected_stream_request}
    defp reply(_message), do: {:error, :expected_streaming}
  end
end
