defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheck do
  alias Jido.{AgentServer, Signal}
  alias Jido.Lab.Runtime
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host
  alias Jido.Shell.ShellSessionServer

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../check_lifecycle.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-cancel-check",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.check.lifecycle"},
      summary: "Stop a running Realm shell check and ignore its delayed success.",
      packages: ~w(jido jido_realm jido_shell),
      fixture: "Memory Realm, local Shell worker, and a delayed completion signal"
    }

  @report "check-report.txt"
  @signal "coding.check.lifecycle"

  @impl true
  def setup(_inputs) do
    with {:ok, shell_workspace} <- Host.open() do
      case start(shell_workspace) do
        {:ok, _state} = ready ->
          ready

        {:error, _} = error ->
          Host.close(shell_workspace)
          error
      end
    end
  end

  defp start(shell_workspace) do
    with {:ok, session} <- Host.shell(shell_workspace),
         {:ok, workspace} <- Workspace.start() do
      path = Workspace.target()

      check = %{
        session: session,
        command: "seq 2 30000",
        report: @report,
        path: path,
        revision: workspace.before[path].revision
      }

      {:ok,
       Map.merge(workspace, %{
         shell_workspace: shell_workspace,
         check: check,
         check_id: Jido.Id.uuid7()
       })}
    end
  end

  @impl true
  def steps do
    [
      step("Start the Realm shell check", :start, &observe_running/2),
      {"Reject a result from a different Shell session", &observe_wrong_session/1},
      %Step{
        step("Reject a result while Shell is running", :complete, &observe_early/2)
        | observe_error: &observe_early/2
      },
      step("Cancel the check and confirm worker exit", :cancel, &observe_cancelled/2),
      step("Deliver a late passing result", :complete, &observe_ignored/2),
      step("Run a failing check in the same Shell", :start, &observe_failed_command/2),
      step("Report a false success for the failed check", :complete, &observe_failed_report/2),
      step("Run a fresh check in the same Shell", :start, &observe_fresh/2),
      step("Record the fresh check result", :complete, &observe_report/2)
    ]
  end

  defp step(label, operation, observe) do
    %Step{
      label: label,
      signal: {@signal, &input(&1.check_id, operation)},
      call_options:
        &[context: %{shell_check: &1.check, shell_result: Map.get(&1, :shell_result)}],
      observe: observe
    }
  end

  defp input(id, :complete), do: %{check_id: id, operation: :complete, exit_status: 0}
  defp input(id, operation), do: %{check_id: id, operation: operation}

  @impl true
  def close(state) do
    try do
      Workspace.close(state)
    after
      Host.close(state.shell_workspace)
    end
  end

  defp observe_running(%{check_id: id} = state, %{check_id: id, status: :running}) do
    with {:ok, %{current_command: %{task: worker}}} when is_pid(worker) <-
           ShellSessionServer.get_state(state.check.session),
         true <- Process.alive?(worker) do
      {:ok, Map.put(state, :worker, worker), [{"Check ID", id}, {"Shell worker", "Running"}]}
    else
      result -> {:error, {:check_worker_not_running, result}}
    end
  end

  defp observe_running(_state, reply), do: {:error, {:expected_running, reply}}

  defp observe_wrong_session(state) do
    with {:ok, other} <- Host.open() do
      try do
        with {:ok, idle} <- Host.shell(other),
             {:ok, %{current_command: nil}} <- ShellSessionServer.get_state(idle),
             signal = Signal.new!(@signal, input(state.check_id, :complete), source: "/lab/check"),
             {:error, %{details: %{reason: :check_binding_changed}}} <-
               Runtime.call(state.agent, signal,
                 context: %{shell_check: %{state.check | session: idle}}
               ),
             {:error, :not_found} <- Workspace.read(state, @report),
             true <- Process.alive?(state.worker) do
          {:ok, state, [{"Other session result", "Rejected"}]}
        else
          result -> {:error, {:unexpected_other_session_result, result}}
        end
      after
        Host.close(other)
      end
    end
  end

  defp observe_early(%{check_id: id} = state, %{details: %{reason: :check_still_running}}) do
    with %{agent: %{state: %{checks: %{^id => %{status: :running}}}}} <-
           AgentServer.snapshot(state.agent),
         {:error, :not_found} <- Workspace.read(state, @report),
         true <- Process.alive?(state.worker) do
      {:ok, state, [{"Early result", "Rejected"}]}
    else
      result -> {:error, {:early_result_changed_state, result}}
    end
  end

  defp observe_early(_state, reply), do: {:error, {:expected_running_rejection, reply}}

  defp observe_cancelled(%{check_id: id} = state, %{check_id: id, status: :cancelled}) do
    with {:ok, %{current_command: nil}} <- ShellSessionServer.get_state(state.check.session),
         false <- Process.alive?(state.worker) do
      {:ok, state, [{"Cancelled check", id}, {"Shell worker", "Stopped"}]}
    else
      result -> {:error, {:check_worker_did_not_stop, result}}
    end
  end

  defp observe_cancelled(_state, reply), do: {:error, {:expected_cancelled, reply}}

  defp observe_ignored(%{check_id: id} = state, %{check_id: id, status: :ignored}) do
    with %{agent: %{state: %{checks: %{^id => %{status: :cancelled}}}}} <-
           AgentServer.snapshot(state.agent),
         {:error, :not_found} <- Workspace.read(state, @report),
         {:ok, :subscribed} <- ShellSessionServer.subscribe(state.check.session, self()) do
      next = next_check(state, "cat /lab-file-that-does-not-exist")
      {:ok, next, [{"Late success", "Ignored"}, {"Check report", "Absent"}]}
    else
      result -> {:error, {:late_result_changed_state, result}}
    end
  end

  defp observe_ignored(_state, reply), do: {:error, {:expected_ignored, reply}}

  defp observe_failed_command(%{check_id: id} = state, %{check_id: id, status: :running}) do
    session = state.check.session

    with :ok <- await_shell_event(session, {:command_started, state.check.command}),
         {:error, %Jido.Shell.Error{}} <- await_shell_event(session, :command_done) do
      result = %{session: session, check_id: id, revision: state.check.revision, status: :failed}
      {:ok, Map.put(state, :shell_result, result), [{"Shell result", "Failed"}]}
    else
      result -> {:error, {:expected_shell_failure, result}}
    end
  end

  defp observe_failed_report(%{check_id: id} = state, %{check_id: id, status: :failed}) do
    with {:error, :not_found} <- Workspace.read(state, @report) do
      {:ok, next_check(state, "echo ready"), [{"Claimed success", "Rejected"}]}
    end
  end

  defp observe_failed_report(_state, result),
    do: {:error, {:failed_shell_check_overridden, result}}

  defp next_check(state, command) do
    %{state | check_id: Jido.Id.uuid7(), check: %{state.check | command: command}}
    |> Map.delete(:shell_result)
  end

  defp observe_fresh(%{check_id: id} = state, %{check_id: id, status: :running}) do
    session = state.check.session

    with :ok <- await_shell_event(session, {:command_started, "echo ready"}),
         :ok <- await_shell_event(session, {:output, "ready\n"}),
         :ok <- await_shell_event(session, :command_done) do
      result = %{session: session, check_id: id, revision: state.check.revision, status: :passed}

      {:ok, Map.put(state, :shell_result, result),
       [{"Fresh check", id}, {"Shell output", "ready"}]}
    end
  end

  defp observe_fresh(_state, reply), do: {:error, {:expected_fresh_check, reply}}

  defp await_shell_event(session, event) do
    receive do
      {:jido_shell_session, ^session, ^event} -> :ok
      {:jido_shell_session, ^session, {:error, reason}} -> {:error, reason}
    after
      2_000 -> {:error, {:missing_shell_event, event}}
    end
  end

  defp observe_report(%{check_id: id} = state, %{check_id: id, status: :passed}) do
    case Workspace.read(state, @report) do
      {:ok, %{content: content}} when content == id <> "\n" ->
        {:ok, state, [{"Fresh check", "Passed"}, {"Report check ID", id}]}

      result ->
        {:error, {:unexpected_report, result}}
    end
  end

  defp observe_report(_state, reply), do: {:error, {:expected_passing_check, reply}}
end
