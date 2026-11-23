defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheck do
  alias Jido.AgentServer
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
      check = %{session: session, command: "seq 2 30000", report: @report}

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
      step("Cancel the check and confirm worker exit", :cancel, &observe_cancelled/2),
      step("Deliver a late passing result", :complete, &observe_ignored/2),
      step("Run a fresh check in the same Shell", :start, &observe_fresh/2),
      step("Record the fresh check result", :complete, &observe_report/2)
    ]
  end

  defp step(label, operation, observe) do
    %Step{
      label: label,
      signal: {"coding.check.lifecycle", &input(&1.check_id, operation)},
      call_options: &[context: %{shell_check: &1.check}],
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
    with %{agent: %{state: %{checks: %{^id => :cancelled}}}} <-
           AgentServer.snapshot(state.agent),
         {:error, :not_found} <- Workspace.read(state, @report),
         {:ok, :subscribed} <- ShellSessionServer.subscribe(state.check.session, self()) do
      next = %{state | check_id: Jido.Id.uuid7(), check: %{state.check | command: "echo ready"}}
      {:ok, next, [{"Late success", "Ignored"}, {"Check report", "Absent"}]}
    else
      result -> {:error, {:late_result_changed_state, result}}
    end
  end

  defp observe_ignored(_state, reply), do: {:error, {:expected_ignored, reply}}

  defp observe_fresh(%{check_id: id} = state, %{check_id: id, status: :running}) do
    session = state.check.session

    with :ok <- await_shell_event(session, {:command_started, "echo ready"}),
         :ok <- await_shell_event(session, {:output, "ready\n"}),
         :ok <- await_shell_event(session, :command_done) do
      {:ok, state, [{"Fresh check", id}, {"Shell output", "ready"}]}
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
