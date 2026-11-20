defmodule JidoLab.Scenarios.TurnMemoryRecovery do
  use JidoLab.Scenario, sources: ["../turn_memory.ex", "../turn_memory/workload.ex"]

  alias Jido.AgentServer
  alias Jido.AgentServer.Pending
  alias Jido.Session
  alias JidoLab.TurnMemory

  @pubsub JidoLab.PubSub
  @wait_ms 5_000

  @impl true
  def definition do
    %{
      id: "turn-memory-recovery",
      packages: ~w(jido jido_ai),
      chapter: "Core",
      group: "Durable turns",
      title: "Recover a committed reply after caller loss",
      description:
        "Exit the submitting process while ReAct is running, then retrieve the retained reply.",
      guide: """
      The scripted model pauses after Jido starts the turn. The scenario exits the submitting
      process, checks that it exited, and releases the model. Try the default submission first.
      Then enable result handoff and use the same Agent Address and turn ID to read the saved reply.
      Acknowledge the result to reopen the agent for new work. The fixture store lives in this Lab node.
      """,
      fields: [%{id: "request", label: "Request label", default: "Printer incident"}]
    }
  end

  @impl true
  def setup(%{"request" => label}), do: {:ok, %{label: label}}

  @impl true
  def steps do
    [
      {"Disconnect the caller with default submission", &run_case(&1, false)},
      {"Recover and acknowledge a retained reply", &run_case(&1, true)}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp run_case(%{label: label} = state, handoff) do
    TurnMemory.with_agent(fn address, server ->
      %{agent_revision: before} = AgentServer.snapshot(server)
      id = Jido.Id.uuid7()

      with :ok <- disconnect_caller(address, id, label, handoff),
           {:ok, status} <- await_idle(address, now_ms() + 10_000),
           %{agent: %{state: %{session: nil}}} <- AgentServer.snapshot(server),
           true <- status.agent_revision == before + 1,
           {:ok, receipt} <- verify_result(address, server, id, handoff) do
        {:ok, state,
         [
           {"Caller", "Exited before the model could finish"},
           {"Turn ID", id},
           {"Committed revision", "#{before} → #{status.agent_revision}"}
           | receipt
         ]}
      else
        false -> {:error, :turn_did_not_commit_once}
        %{agent: _agent} -> {:error, :agent_kept_caller_history}
        {:error, _reason} = error -> error
      end
    end)
  end

  defp disconnect_caller(address, id, label, handoff) do
    topic = TurnMemory.reply_topic(id)
    :ok = Phoenix.PubSub.subscribe(@pubsub, topic)
    {signal, context} = TurnMemory.request("lab-recovery #{id} #{label}", Session.new())

    {caller, monitor} =
      spawn_monitor(fn ->
        case Jido.submit(TurnMemory, address, signal,
               context: context,
               turn_id: id,
               result_handoff: handoff
             ) do
          %Pending{turn_id: ^id} ->
            receive do
              {:exit_caller, ^id} -> :ok
            after
              @wait_ms * 2 -> exit(:caller_disconnect_timed_out)
            end

          result ->
            exit({:submission_failed, result})
        end
      end)

    try do
      receive do
        {:turn_memory_model_waiting, ^id, worker} ->
          with :ok <- exit_caller(caller, monitor, id) do
            send(worker, {:turn_memory_continue, id})
            :ok
          end

        {:DOWN, ^monitor, :process, ^caller, reason} ->
          {:error, {:caller_exited_before_model, reason}}
      after
        @wait_ms -> {:error, :model_did_not_start}
      end
    after
      send(caller, {:exit_caller, id})
      Process.demonitor(monitor, [:flush])
      Phoenix.PubSub.unsubscribe(@pubsub, topic)
    end
  end

  defp exit_caller(caller, monitor, id) do
    send(caller, {:exit_caller, id})

    receive do
      {:DOWN, ^monitor, :process, ^caller, :normal} -> :ok
      {:DOWN, ^monitor, :process, ^caller, reason} -> {:error, {:caller_exit, reason}}
    after
      @wait_ms -> {:error, :caller_still_running}
    end
  end

  defp await_idle(address, deadline) do
    case Jido.status(TurnMemory, address) do
      %{work_state: :idle, effects: :none, durability: :durable} = status ->
        {:ok, status}

      %{work_state: :faulted} = status ->
        {:error, {:turn_faulted, status.last_outcome}}

      {:error, _reason} = error ->
        error

      status ->
        if now_ms() < deadline do
          Process.sleep(25)
          await_idle(address, deadline)
        else
          {:error, {:turn_did_not_settle, status.work_state}}
        end
    end
  end

  defp verify_result(address, _server, id, false) do
    case Jido.turn_result(TurnMemory, address, id) do
      {:error, :not_found} -> {:ok, [{"Saved reply", "Unavailable with default submission"}]}
      result -> {:error, {:unexpected_saved_reply, result}}
    end
  end

  defp verify_result(address, server, id, true) do
    with {:ok,
          %{
            turn_id: ^id,
            status: :committed,
            reply: %{
              data: %{status: :completed, output: reply, session_entries: [_ | _] = entries}
            }
          }} <- Jido.turn_result(TurnMemory, address, id),
         %{admission: :blocked} <- Jido.status(TurnMemory, address),
         :ok <- Jido.acknowledge_turn_result(TurnMemory, address, id),
         {:ok, restored} when restored != server <- Jido.resolve_agent(TurnMemory, address),
         {:error, :not_found} <- Jido.turn_result(TurnMemory, address, id),
         %{admission: :open} <- Jido.status(TurnMemory, address) do
      {:ok,
       [
         {"Recovered reply", reply},
         {"Session entries recovered", to_string(length(entries))},
         {"Before acknowledgement", "Admission blocked while the result was retained"},
         {"After acknowledgement", "Result cleared and admission reopened in a new activation"}
       ]}
    else
      result -> {:error, {:result_handoff_check_failed, result}}
    end
  end

  defp now_ms, do: System.monotonic_time(:millisecond)
end
