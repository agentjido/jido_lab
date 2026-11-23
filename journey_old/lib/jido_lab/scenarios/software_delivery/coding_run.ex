defmodule Jido.Lab.Journeys.SoftwareDelivery.CodingRun do
  alias Jido.Lab.Journeys.SoftwareDelivery.Agent
  alias Jido.Harness.Run

  @timeout 5_000

  def patch_in(checkout, executable) do
    with_run(checkout, executable, "patch", &completed/2)
  end

  @doc false
  def run_fixture_in(checkout, executable, prompt) do
    with_run(checkout, executable, prompt, fn run_id, _checkout ->
      case Run.await(run_id, @timeout) do
        {:ok, %{status: :completed} = result} -> {:ok, result}
        other -> {:error, {:fixture_run_did_not_complete, other}}
      end
    end)
  end

  def with_run(worktree, executable, prompt, check) do
    signal = Agent.start_signal!(%{prompt: prompt})
    context = %{run_options: %{cwd: worktree, acp_path: executable, runtime_timeout_ms: @timeout}}

    with {:ok, %{status: :committed, reply: %{data: %{run_id: run_id}}}} <-
           Agent.with_fixture(&Jido.AgentServer.call(&1, signal, context: context)) do
      try do
        check.(run_id, worktree)
      after
        case Run.prune(run_id) do
          :ok ->
            :ok

          {:error, _reason} ->
            Run.cancel(run_id)
            Run.await(run_id, @timeout)
            Run.prune(run_id)
        end
      end
    else
      other -> {:error, {:could_not_start_fixture_run, other}}
    end
  end

  defp completed(run_id, worktree) do
    with {:ok, %{status: :completed} = result} <- Run.await(run_id, @timeout),
         {:ok, events} <- Run.replay(run_id),
         {:ok, contents} <- File.read(Path.join(worktree, "README.md")) do
      {:ok, %{result: result, events: events, contents: contents}}
    else
      other -> {:error, {:fixture_run_did_not_complete, other}}
    end
  end
end
