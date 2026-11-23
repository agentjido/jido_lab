defmodule Jido.Lab.V3JobRecovery do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../job_queue.ex", "../../job_worker.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jido.Lab.ScriptedReview
  alias __MODULE__.Worker

  @instance __MODULE__.Runtime
  @namespace "lab/job-recovery"
  @job "batch-27"

  @impl true
  def definition do
    %{
      id: "v3-job-recovery",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.job_recovery.enqueue")
      },
      summary: "Restore a queued job, keep one alert through retries, and record one completion.",
      packages: ~w(jido),
      fixture: "File checkpoint, two simulated worker errors, and scripted model review"
    }
  end

  @impl true
  def steps, do: [{"Recover the queue and retry the job", &prove/1}]

  def exercise(failures \\ 2) do
    # Jido names the local processes for this instance. Run one fixture at a time.
    :global.trans({__MODULE__, self()}, fn ->
      path = Path.join(System.tmp_dir!(), "lab-job-recovery-" <> Jido.Id.uuid7())
      {:ok, worker} = Worker.start_link(failures)

      opts = [
        name: @instance,
        namespace: @namespace,
        persistence: {Jido.Persistence.File, path: path}
      ]

      try do
        with {:ok, {address, before}} <- with_runtime(opts, &checkpoint/0),
             {:ok, run} <- with_runtime(opts, fn -> resume(address) end),
             {:ok, on_disk} <- with_runtime(opts, fn -> restored_state(address) end) do
          {:ok,
           Map.merge(run, %{
             before_restart: before,
             on_disk: on_disk,
             calls: Worker.calls()
           })}
        end
      after
        Agent.stop(worker)
        File.rm_rf(path)
      end
    end)
  end

  defp checkpoint do
    with {:ok, address} <- Jido.agent_address(@instance, "daily-reports"),
         {:ok, ^address} <- Jido.create_agent(@instance, address, IncidentAgent),
         {:ok, server} <- activate(address),
         {:ok, %{pending: [@job]}} <- call(address, IncidentAgent.enqueue_signal!(%{id: @job})),
         {:ok, %{status: :retry_pending, id: @job}} <- attempt(address) do
      {:ok, {address, snapshot(server)}}
    else
      {:error, _reason} = error -> error
      other -> {:error, {:unexpected_checkpoint_result, other}}
    end
  end

  defp resume(address) do
    with {:ok, server} <- activate(address),
         restored = snapshot(server),
         {:ok, second} <- attempt(address),
         {:ok, third} <- attempt(address),
         {:ok, repeated} <- attempt(address) do
      {:ok, %{restored: restored, outcomes: [second, third, repeated], final: snapshot(server)}}
    end
  end

  defp restored_state(address) do
    with {:ok, server} <- activate(address), do: {:ok, snapshot(server)}
  end

  defp snapshot(server) do
    server
    |> Jido.AgentServer.snapshot()
    |> then(&Map.take(&1.agent.state, [:pending, :attempts, :alerts, :receipts]))
  end

  defp attempt(address) do
    call(address, IncidentAgent.attempt_signal!(%{id: @job}))
  end

  defp activate(address) do
    with {:ok, server} <- Jido.activate_agent(@instance, address),
         :ok <- Jido.AgentServer.await_ready(server) do
      {:ok, server}
    end
  end

  defp call(address, signal) do
    case Jido.call(@instance, address, signal) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp with_runtime(opts, run) do
    with {:ok, supervisor} <- Jido.start_link(opts) do
      try do
        run.()
      after
        Supervisor.stop(supervisor)
      end
    end
  end

  defp prove(state) do
    with {:ok,
          %{
            before_restart: %{pending: [@job]} = before,
            restored: before,
            outcomes: [%{status: :retry_pending}, %{status: :completed}, %{status: :replayed}],
            final:
              %{pending: [], alerts: %{@job => _alert}, receipts: %{@job => receipt}} = final,
            on_disk: final,
            calls: [_first, _second, _third]
          } = evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check which job was restored, how often it alerted and completed, and what remains.",
             evidence,
             "The same job retried after restart, raised one alert, and completed once."
           ) do
      {:ok, state,
       [
         {"Restored job", @job},
         {"Worker results", "Two transient errors, then success"},
         {"Alert records", Integer.to_string(map_size(final.alerts))},
         {"Completion receipt",
          "#{receipt.job_id} · attempt #{receipt.attempt} · #{receipt.result}"},
         {"Final queue", "Empty after replay and another restart"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_job_recovery_evidence, other}}
    end
  end
end
