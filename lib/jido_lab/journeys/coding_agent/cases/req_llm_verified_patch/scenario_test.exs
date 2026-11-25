defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMVerifiedPatchTest do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Thread}
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.{Evidence, Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMVerifiedPatch, as: Scenario
  alias __MODULE__.{FailAfterEdit, RetryPatch}

  @tag :lab_verification
  test "the guided run verifies the change read back from Realm" do
    evidence = start_run() |> assert_patch() |> Map.new()

    assert evidence["Observed diff"] =~ "-      value -> value || default"
    assert evidence["Observed diff"] =~ "+      value -> value"
  end

  @tag :lab_verification
  test "the guided run fails when the signal produces no file change" do
    run = start_run()
    state = %{run.state | request: %{limits: %{model_calls: 1}}}

    assert %{status: :failed, state: nil, history: [{_, error}]} =
             Run.complete(%{run | state: state})

    assert values(error)["Error"] =~ "file_unchanged"
    refute Process.alive?(state.session)
  end

  @tag :lab_verification
  test "a retry after inference fails keeps one edit and excludes the failed request" do
    assert {:ok, workspace} = Workspace.start()

    try do
      path = Workspace.target()
      original = workspace.before[path]
      expected = PatchFixture.apply_fix(original.content)
      first = Agent.request_signal!(%{input: PatchFixture.issue()})

      assert {:ok, %{status: :failed, request_id: failed_id, tool_attempts: attempts} = failure} =
               Runtime.call(workspace.agent, first, Workspace.inference_options(FailAfterEdit))

      assert failed_id == first.id

      assert [%{tool_name: "edit", status: :ok}] =
               Enum.filter(attempts, &(&1.tool_name == "edit"))

      assert List.last(failure.model_attempts).outcome.reason == "fixture_lost_final_answer"

      assert {:ok, %{revision: revised, content: ^expected}} = Workspace.read(workspace, path)
      refute revised == original.revision

      retry = Agent.request_signal!(%{input: PatchFixture.issue()})

      assert {:ok, %{status: :completed, request_id: retry_id, tool_attempts: [read]}} =
               Runtime.call(workspace.agent, retry, Workspace.inference_options(RetryPatch))

      assert retry_id == retry.id
      refute retry_id == failed_id
      assert %{tool_name: "read", status: :ok, output: %{"revision" => ^revised}} = read

      assert {:ok, after_retry} = Workspace.observe(workspace)
      assert %{revision: ^revised, content: ^expected} = after_retry[path]
      assert Map.delete(after_retry, path) == Map.delete(workspace.before, path)

      session = AgentServer.snapshot(workspace.agent).agent.state.session

      assert {:ok, %{decisions: decisions}} = Projection.explain(session, %{})
      assert [_ | _] = failed = Enum.filter(decisions, &(&1.refs[:request_id] == failed_id))
      assert Enum.all?(failed, &match?(%{state: :excluded, reason: :request_not_completed}, &1))

      assert [%{refs: %{request_id: ^failed_id}}] =
               for(
                 entry <- Thread.to_list(session.thread),
                 entry.kind == :ai_tool_attempt,
                 entry.payload["tool_name"] == "edit",
                 entry.payload["status"] == "ok",
                 do: entry
               )
    after
      Workspace.close(workspace)
    end
  end

  @tag :live
  @tag timeout: 330_000
  test "the scenario verifies the patch made with the LM Studio model" do
    model = System.get_env("JIDO_LAB_CODING_MODEL", "lfm3-1.7b")
    base_url = System.get_env("LMSTUDIO_BASE_URL", "http://127.0.0.1:1234/v1")

    assert {:ok, state} =
             Scenario.setup_model(
               "lmstudio:" <> model,
               [base_url: base_url, reasoning_effort: :none],
               model
             )

    run = track_run(%Run{module: Scenario, state: state, status: :running})

    for {key, value} <- assert_patch(run), do: IO.puts("#{key}\n#{value}")
  end

  defp assert_patch(run) do
    assert %{state: nil, status: :passed, history: [{_, verification}]} = Run.complete(run)
    evidence = values(verification)

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Expected change"] =~ "value -> value"
    assert evidence["Observed diff"] =~ "value -> value"
    assert evidence["Before revision"] != evidence["Observed revision"]
    assert evidence["Other files"] == "Unchanged"
    refute Process.alive?(run.state.session)

    verification.values
  end

  defp start_run do
    assert {:ok, run} =
             Run.start(%{module: Scenario, fields: Scenario.definition().fields}, %{})

    track_run(run)
  end

  defp track_run(%Run{state: %{session: session}} = run) do
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)
    run
  end

  defp values(evidence), do: Map.new(Evidence.normalize(evidence, nil).values)

  defmodule FailAfterEdit do
    use Jido.Lab.Inference.Fixture

    @impl true
    def generate_text(model, context, options) do
      case List.last(context.messages) do
        %{role: :tool, name: "edit"} -> super(model, context, options)
        _ -> PatchFixture.generate_text(model, context, options)
      end
    end

    defp reply(_message), do: {:error, :fixture_lost_final_answer}
  end

  defmodule RetryPatch do
    use Jido.Lab.Inference.Fixture

    @impl true
    def generate_text(model, context, options) do
      case Enum.map(context.messages, & &1.role) do
        [:system, :user] -> super(model, context, options)
        [:system, :user, :assistant, :tool] -> super(model, context, options)
        _ -> {:error, :failed_request_entered_model_context}
      end
    end

    defp reply(%{role: :user}), do: {:tool, "read", %{path: Workspace.target()}}

    defp reply(%{role: :tool, name: "read", content: [%{text: text}]}) do
      expected = PatchFixture.apply_fix(Workspace.baseline_source())

      case Jason.decode(text) do
        {:ok, %{"content" => ^expected}} -> {:text, "The requested edit is already present."}
        _ -> {:error, :required_edit_missing}
      end
    end
  end
end
