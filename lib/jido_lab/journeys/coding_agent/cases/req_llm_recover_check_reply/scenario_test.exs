defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMRecoverCheckReplyVerification do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Realm}
  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMRecoverCheckReply, as: Scenario
  alias __MODULE__.ModelFixture

  @count "checks/runs.txt"

  @tag :lab_verification
  test "a lost reply is recovered by ID without running the named check again" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{session: session, request_id: id} = run.state
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["First reply"] == "Dropped"
    assert evidence["Caller handle released"]
    assert evidence["Agent activation replaced"]
    assert evidence["Recovered run"] == id
    assert evidence["Check runs"] == "1"
    assert evidence["Changed request"] == "Rejected"
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "model tool replay after a lost reply recovers one run across agent restart" do
    assert {:ok, workspace} = Scenario.setup(%{})

    try do
      verify_model_replay(workspace)
    after
      Workspace.close(workspace)
    end
  end

  defp verify_model_replay(workspace) do
    id = workspace.request_id
    request = check_request(id, "sync")
    opts = [context: %{jido_ai_inference_client: ModelFixture}, admission_timeout: 30_000]
    assert %AgentServer.Pending{} = handle = AgentServer.submit(workspace.agent, request, opts)
    assert :ok = AgentServer.abandon(handle)

    assert {:ok, %{id: ^id, status: :succeeded, output: "ReqLLM lookup found\n"} = receipt} =
             await_receipt(workspace, System.monotonic_time(:millisecond) + 15_000)

    assert {:ok, %{content: "1"} = count} = Workspace.read(workspace, @count)
    %{agent: %{id: agent_id}} = AgentServer.snapshot(workspace.agent)
    assert :ok = Runtime.stop_agent(workspace.agent)
    refute Process.alive?(workspace.agent)
    assert {:ok, replacement} = Workspace.start_agent(workspace, Agent, id: agent_id)
    call_options = Workspace.inference_options(ModelFixture)

    try do
      assert {:ok, %{status: :completed, tool_attempts: [recovered]}} =
               Runtime.call(replacement, check_request(id, "sync"), call_options)

      assert %{tool_name: "run_named_check", status: :ok, output: model_receipt} = recovered
      assert model_receipt == Jason.decode!(Jason.encode!(receipt))

      assert {:ok, %{status: :completed, tool_attempts: [changed]}} =
               Runtime.call(replacement, check_request(id, "background"), call_options)

      assert %{tool_name: "run_named_check", output: %{"status" => "request_conflict"}} = changed
      assert Realm.run_status(workspace.host, :work, id) == {:ok, receipt}
      assert Workspace.read(workspace, @count) == {:ok, count}
    after
      Runtime.stop_agent(replacement)
    end
  end

  defp await_receipt(workspace, deadline) do
    case Realm.run_status(workspace.host, :work, workspace.request_id) do
      {:error, :not_found} -> poll_receipt(workspace, deadline)
      {:ok, %{status: :running}} -> poll_receipt(workspace, deadline)
      result -> result
    end
  end

  defp poll_receipt(workspace, deadline) do
    if System.monotonic_time(:millisecond) < deadline do
      Process.sleep(10)
      await_receipt(workspace, deadline)
    else
      {:error, :check_result_timeout}
    end
  end

  defp check_request(id, mode) do
    Agent.request_signal!(%{input: Jason.encode!(%{request_id: id, mode: mode})})
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user, content: [%{text: text}]}) do
      {:tool, "run_named_check", Jason.decode!(text)}
    end

    defp reply(%{name: "run_named_check", content: [%{text: text}]}) do
      case Jason.decode(text) do
        {:ok, %{"status" => status}} when status in ["succeeded", "request_conflict"] ->
          {:text, "Check result received."}

        _ ->
          {:error, :unexpected_check_result}
      end
    end

    defp reply(_message), do: {:error, :unexpected_fixture_turn}
  end
end
