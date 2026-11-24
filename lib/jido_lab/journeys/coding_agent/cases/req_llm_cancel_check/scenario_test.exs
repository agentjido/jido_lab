defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheckVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheck, as: Scenario
  alias Jido.Shell.{Error, ShellSession, ShellSessionServer}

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
end
