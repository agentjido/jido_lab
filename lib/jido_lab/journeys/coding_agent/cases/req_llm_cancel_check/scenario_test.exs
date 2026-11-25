defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheckVerification do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Signal}
  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheck, as: Scenario
  alias Jido.Shell.{Error, ShellSession, ShellSessionServer}
  alias __MODULE__.ModelFixture

  defmodule RejectCancelBackend do
    @behaviour Jido.Shell.Backend

    alias Jido.Shell.Backend.Local

    @impl true
    defdelegate init(config), to: Local
    @impl true
    defdelegate terminate(state), to: Local
    @impl true
    defdelegate cwd(state), to: Local
    @impl true
    defdelegate cd(state, path), to: Local

    @impl true
    def execute(state, "wait_for_exit", [], _opts) do
      {:ok, worker} =
        Task.Supervisor.start_child(state.task_supervisor, fn ->
          receive do
            :exit -> exit(:worker_failed)
          end
        end)

      {:ok, worker, state}
    end

    def execute(state, command, args, opts), do: Local.execute(state, command, args, opts)

    @impl true
    def cancel(_state, _ref), do: {:error, :cancel_rejected}
  end

  @tag :lab_verification
  test "cancellation stops the Shell worker and a late result leaves the report absent" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    assert %{status: :passed, history: history, state: nil} = Run.complete(run)

    values = Enum.flat_map(history, &elem(&1, 1))
    assert {"Shell worker", "Running"} in values
    assert {"Other session result", "Rejected"} in values
    assert {"Early result", "Rejected"} in values
    assert {"Shell worker", "Stopped"} in values
    assert {"Cancelled check", run.state.check_id} in values
    assert {"Late success", "Ignored"} in values
    assert {"Check report", "Absent"} in values
    assert {"Claimed success", "Rejected"} in values
    assert {"Fresh check", "Passed"} in values
    refute {"Report check ID", run.state.check_id} in values
    refute Process.alive?(run.state.agent)
  end

  @tag :lab_verification
  test "a late pass cannot settle the replacement model request or a different revision" do
    assert {:ok, state} = Scenario.setup(%{})

    try do
      verify_revision_bound_replacement(state)
    after
      Scenario.close(state)
    end
  end

  defp verify_revision_bound_replacement(state) do
    %{session: session, path: path, report: report} = original = state.check
    {old_request, old_revision} = model_check_request(state, "Check the original revision.")
    assert old_revision == original.revision
    assert {:ok, %{status: :running}} = lifecycle(state, old_request, :start, original)
    assert {:ok, %{current_command: %{task: worker}}} = ShellSessionServer.get_state(session)
    assert {:ok, %{status: :cancelled}} = lifecycle(state, old_request, :cancel, original)
    refute Process.alive?(worker)

    assert {:ok, _} = Workspace.write(state, path, state.before[path].content <> "\n# Updated\n")
    assert {:ok, %{revision: revision}} = Workspace.read(state, path)
    {request, ^revision} = model_check_request(state, "Check the updated revision.")
    refute request == old_request
    refute revision == old_revision

    updated = %{original | command: "echo ready", revision: revision}
    assert {:ok, :subscribed} = ShellSessionServer.subscribe(session, self())
    assert {:ok, %{status: :running}} = lifecycle(state, request, :start, updated)
    assert_receive {:jido_shell_session, ^session, {:output, "ready\n"}}, 5_000
    assert_receive {:jido_shell_session, ^session, :command_done}, 5_000

    late = %{session: session, check_id: old_request, revision: old_revision, status: :passed}
    assert {:ok, %{status: :ignored}} = lifecycle(state, old_request, :complete, original, late)

    assert {:error, %{details: %{reason: :check_result_not_observed}}} =
             lifecycle(state, request, :complete, updated, late)

    assert {:error, %{details: %{reason: :check_result_not_observed}}} =
             lifecycle(state, request, :complete, updated, %{late | check_id: request})

    assert Workspace.read(state, report) == {:error, :not_found}

    assert %{agent: %{state: %{checks: checks}}} = AgentServer.snapshot(state.agent)
    assert %{status: :cancelled, revision: ^old_revision} = checks[old_request]
    assert %{status: :running, revision: ^revision} = checks[request]

    observed = %{late | check_id: request, revision: revision}

    assert {:ok, %{check_id: ^request, status: :passed}} =
             lifecycle(state, request, :complete, updated, observed)

    assert {:ok, %{content: content}} = Workspace.read(state, report)
    assert content == request <> "\n"
  end

  defp model_check_request(state, input) do
    schema = %{
      "type" => "object",
      "properties" => %{"source_ref" => %{"type" => "string"}},
      "required" => ["source_ref"],
      "additionalProperties" => false
    }

    signal = Agent.request_signal!(%{input: input, output_schema: schema})

    assert {:ok, %{status: :completed, request_id: request, output: %{"source_ref" => revision}}} =
             Runtime.call(state.agent, signal, Workspace.inference_options(ModelFixture))

    assert request == signal.id
    {request, revision}
  end

  defp lifecycle(state, id, operation, check, result \\ nil) do
    signal =
      Signal.new!("coding.check.lifecycle", %{check_id: id, operation: operation},
        source: "/lab/cancel-check/test"
      )

    Runtime.call(state.agent, signal,
      context: %{shell_check: check, shell_result: result},
      timeout: 30_000
    )
  end

  @tag :lab_verification
  @tag capture_log: true
  test "a worker crash clears the Shell command after the backend refuses cancellation" do
    session = ShellSession.generate_id()
    tasks = start_supervised!(Task.Supervisor)

    start_supervised!(
      {ShellSessionServer,
       session_id: session,
       workspace_id: "lab-cancel-check",
       backend: {RejectCancelBackend, %{task_supervisor: tasks}}}
    )

    assert {:ok, :subscribed} = ShellSessionServer.subscribe(session, self())
    assert {:ok, :accepted} = ShellSessionServer.run_command(session, "wait_for_exit")
    assert {:ok, %{current_command: %{task: worker}}} = ShellSessionServer.get_state(session)

    assert {:error,
            %Error{code: {:command, :cancel_failed}, context: %{reason: :cancel_rejected}}} =
             ShellSessionServer.cancel(session)

    assert {:ok, %{current_command: %{task: ^worker}}} = ShellSessionServer.get_state(session)

    send(worker, :exit)
    assert_receive {:jido_shell_session, ^session, {:command_crashed, :worker_failed}}, 1_000
    assert {:ok, %{current_command: nil}} = ShellSessionServer.get_state(session)

    assert {:ok, :accepted} = ShellSessionServer.run_command(session, "echo retry")
    assert_receive {:jido_shell_session, ^session, {:output, "retry\n"}}, 1_000
    assert_receive {:jido_shell_session, ^session, :command_done}, 1_000
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user}), do: {:tool, "read", %{path: Workspace.target()}}

    defp reply(%{name: "read", content: [%{text: text}]}) do
      %{"revision" => revision} = Jason.decode!(text)
      {:object, %{"source_ref" => revision}}
    end

    defp reply(_message), do: {:error, :unexpected_fixture_turn}
  end
end
