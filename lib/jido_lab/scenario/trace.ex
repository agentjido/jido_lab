defmodule Jido.Lab.Scenario.Trace do
  @moduledoc "Captures one signal turn and its calls for an opted-in fixture run."

  alias Jido.Lab.Runtime
  alias Jido.Signal
  alias Jido.Signal.Context

  @operation [:jido_lab, :scenario, :operation]
  @events [
    [:jido, :action, :stop],
    [:jido, :action, :exception],
    @operation ++ [:stop],
    @operation ++ [:exception]
  ]

  def capture(root, agent, signal, opts) do
    parent = Context.get_trace(signal) || root
    span = Jido.Trace.child(parent, causation_id: parent.causation_id)
    {:ok, signal} = Context.put_trace(signal, span)
    turn_id = opts[:turn_id] || Jido.Id.uuid7()
    context = Map.new(opts[:context] || %{}) |> Map.put(:lab_trace_calls, true)
    opts = Keyword.merge(opts, turn_id: turn_id, context: context)
    events = :ets.new(__MODULE__, [:ordered_set, :public])
    handler = {__MODULE__, span.span_id}
    scope = {events, turn_id, span.trace_id, span.span_id}

    try do
      :ok = :telemetry.attach_many(handler, @events, &__MODULE__.record/4, scope)
      started = System.monotonic_time()
      result = Runtime.call_turn(agent, signal, opts)
      duration = elapsed_us(System.monotonic_time() - started)
      rows = Enum.map(:ets.tab2list(events), &elem(&1, 1))
      {actions, calls} = Enum.split_with(rows, &(&1.kind == :action))

      trace = %{
        trace_id: span.trace_id,
        span_id: span.span_id,
        parent_span_id: span.parent_span_id,
        signal_id: signal.id,
        signal_type: signal.type,
        input: signal.data,
        duration_us: duration,
        actions: actions,
        calls: calls,
        turn: turn_summary(result, turn_id)
      }

      {result, trace}
    after
      :telemetry.detach(handler)
      :ets.delete(events)
    end
  end

  def operation(
        %{lab_trace_calls: true, turn_id: turn_id, trace_context: trace},
        name,
        input,
        call
      ) do
    metadata = %{
      turn_id: turn_id,
      name: name,
      input: input,
      trace_id: trace.trace_id,
      parent_span_id: trace.parent_span_id
    }

    :telemetry.span(@operation, metadata, fn ->
      result = call.()
      {result, Map.put(metadata, :output, call_output(result))}
    end)
  end

  def operation(_context, _name, _input, call), do: call.()

  @doc false
  def record(
        event,
        measurements,
        %{turn_id: turn_id, trace_id: trace_id, parent_span_id: parent} = metadata,
        {table, turn_id, trace_id, parent}
      ) do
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

  defp turn_summary({:ok, turn}, _turn_id) do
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

  defp turn_summary({:error, error}, turn_id) do
    {id, status} = if error == :timeout, do: {turn_id, :unknown}, else: {nil, :rejected}
    %{id: id, agent: nil, activation: nil, status: status, reply: nil, error: error}
  end

  defp elapsed_us(duration), do: System.convert_time_unit(duration, :native, :microsecond)
end
