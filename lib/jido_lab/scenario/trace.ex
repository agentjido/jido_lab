defmodule Jido.Lab.Scenario.Trace do
  @moduledoc "Captures one signal turn and its calls for an opted-in fixture run."

  alias Jido.{AgentServer, Signal}
  alias Jido.Signal.Context

  @operation [:jido_lab, :scenario, :operation]
  @events [
    [:jido, :action, :stop],
    [:jido, :action, :exception],
    @operation ++ [:stop],
    @operation ++ [:exception]
  ]

  def capture(root, agent, signal, opts) do
    {:ok, signal} = Context.put_trace(signal, Jido.Trace.child(root))
    turn_id = opts[:turn_id] || Jido.Id.uuid7()
    context = Map.new(opts[:context] || %{}) |> Map.put(:lab_trace_calls, true)
    opts = Keyword.merge(opts, turn_id: turn_id, context: context)
    events = :ets.new(__MODULE__, [:ordered_set, :public])
    handler = {__MODULE__, turn_id}

    try do
      :ok = :telemetry.attach_many(handler, @events, &__MODULE__.record/4, {events, turn_id})
      started = System.monotonic_time()
      result = call_agent(agent, signal, opts)
      duration = elapsed_us(System.monotonic_time() - started)
      rows = Enum.map(:ets.tab2list(events), &elem(&1, 1))
      {actions, calls} = Enum.split_with(rows, &(&1.kind == :action))

      trace = %{
        trace_id: root.trace_id,
        signal_id: signal.id,
        signal_type: signal.type,
        input: signal.data,
        duration_us: duration,
        actions: actions,
        calls: calls,
        turn: turn_summary(result)
      }

      {result, trace}
    after
      :telemetry.detach(handler)
      :ets.delete(events)
    end
  end

  def operation(%{lab_trace_calls: true, turn_id: turn_id}, name, input, call) do
    :telemetry.span(@operation, %{turn_id: turn_id, name: name}, fn ->
      result = call.()
      {result, %{turn_id: turn_id, name: name, input: input, output: call_output(result)}}
    end)
  end

  def operation(_context, _name, _input, call), do: call.()

  @doc false
  def record(event, measurements, %{turn_id: turn_id} = metadata, {table, turn_id}) do
    row = event_row(event, metadata, elapsed_us(Map.get(measurements, :duration, 0)))
    :ets.insert(table, {System.unique_integer([:monotonic, :positive]), row})
  rescue
    # The caller can detach while an in-flight event still holds the table reference.
    ArgumentError -> :ok
  end

  def record(_event, _measurements, _metadata, _config), do: :ok

  defp event_row([:jido, :action, phase], metadata, duration) do
    %{
      kind: :action,
      name: metadata[:action_name] || inspect(metadata[:action]),
      status: metadata[:outcome] || phase,
      duration_us: duration
    }
  end

  defp event_row(event, metadata, duration) do
    %{
      kind: :call,
      name: metadata.name,
      status: call_status(metadata[:output], List.last(event)),
      duration_us: duration,
      input: metadata[:input],
      output: metadata[:output]
    }
  end

  defp call_output({:ok, %{content: _} = file}), do: {:ok, Map.delete(file, :content)}
  defp call_output(result), do: result

  defp call_status({:ok, %{status: status}}, _phase), do: status
  defp call_status({:ok, _}, _phase), do: :ok
  defp call_status({:error, _}, _phase), do: :error
  defp call_status(_output, phase), do: phase

  defp turn_summary({:ok, turn}) do
    reply =
      case turn.reply do
        %Signal{} = signal -> %{id: signal.id, type: signal.type, data: signal.data}
        nil -> nil
      end

    %{
      id: turn.turn_id,
      agent: turn.agent_address.id,
      activation: turn.agent_activation_id,
      status: turn.status,
      reply: reply,
      error: turn.error
    }
  end

  defp turn_summary({:error, error}) do
    %{id: nil, agent: nil, activation: nil, status: :rejected, reply: nil, error: error}
  end

  defp call_agent(agent, signal, opts) do
    AgentServer.call(agent, signal, opts)
  catch
    :exit, {reason, {_, _, _}} when is_atom(reason) -> {:error, reason}
  end

  defp elapsed_us(duration), do: System.convert_time_unit(duration, :native, :microsecond)
end
