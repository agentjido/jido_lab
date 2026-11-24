defmodule Jido.Lab.RunTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Scenario.{Step, Trace}
  alias Jido.{AgentServer, Signal}

  defmodule UnexpectedObservation do
    def setup(_), do: {:ok, self()}

    def steps do
      [{"Read provider evidence", fn _ -> {:ok, %{revision: "different"}} end}]
    end

    def close(owner) do
      send(owner, :closed)
      :ok
    end
  end

  defmodule FailedObservation do
    def setup(_), do: {:ok, self()}

    def steps do
      [{"Read provider evidence", fn _ -> raise "private provider data" end}]
    end

    defdelegate close(owner), to: UnexpectedObservation
  end

  defmodule Probe do
    use Jido.Agent, name: "lab_observation_probe"

    state do
      schema(Jido.Joi.object(%{released: Jido.Joi.boolean() |> Jido.Joi.default(false)}))
    end

    routes do
      signal_source("/lab/observation-probe")

      route "probe.read" do
        action %{} do
          {:ok, %{revision: "saved"}}
        end

        state(:unchanged)
        reply("probe.read.result", from: output())
      end

      route "probe.provider" do
        action input, schema: Jido.Joi.map(), context: context do
          Jido.Lab.Scenario.Trace.operation(context, "provider.read", input, context.provider)
        end

        state(:unchanged)
        reply("probe.provider.result", from: output())
      end

      route "probe.hold" do
        action %{}, context: context do
          context.release.()
          {:ok, %{released: true}}
        end

        state(from: output())
        reply("probe.hold.result", from: output())
      end
    end
  end

  defmodule FailedTracedObservation do
    def setup(_) do
      with {:ok, agent} <- Runtime.start_agent(Probe), do: {:ok, %{agent: agent}}
    end

    def steps do
      [
        %Step{
          label: "Check the saved revision",
          signal: {"probe.read", %{}},
          observe: fn _, _ -> raise "invalid observation" end
        }
      ]
    end

    def close(state), do: Runtime.stop_agent(state.agent)
  end

  defmodule FailedCleanup do
    defdelegate setup(params), to: FailedTracedObservation

    def steps do
      [
        %Step{
          label: "Check the saved revision",
          signal: {"probe.read", %{}},
          observe: fn state, %{revision: revision} -> {:ok, state, [{"Revision", revision}]} end
        }
      ]
    end

    def close(state) do
      :ok = Runtime.stop_agent(state.agent)
      raise "private cleanup data"
    end
  end

  test "a cleanup exception keeps the completed signal evidence and fails the run" do
    entry = %{fields: [], module: FailedCleanup, trace: true}
    assert {:ok, run} = Run.start(entry, %{})

    assert %Run{
             status: :failed,
             history: [
               {"Close run resources", [{"Error", error}]},
               {"Check the saved revision",
                [{"Input signal", "probe.read"}, {"Revision", "saved"}]}
             ],
             traces: %{0 => %{turn: %{status: :committed}}}
           } = Run.complete(run)

    assert error =~ "cleanup_exception"
    refute error =~ "private cleanup data"
    refute Process.alive?(run.state.agent)
  end

  test "an unexpected successful provider shape fails the scenario and closes its resources" do
    entry = %{fields: [], module: UnexpectedObservation}
    assert {:ok, run} = Run.start(entry, %{})

    assert %Run{
             status: :failed,
             state: nil,
             history: [{"Read provider evidence", [{"Error", error}]}]
           } = Run.complete(run)

    assert error =~ "invalid_step_result"
    assert_receive :closed
  end

  test "an observer exception closes resources and reports its source without the input data" do
    entry = %{fields: [], module: FailedObservation}
    assert {:ok, run} = Run.start(entry, %{})

    assert %Run{
             status: :failed,
             state: nil,
             history: [{"Read provider evidence", [{"Error", error}]}]
           } = Run.complete(run)

    assert error =~ "step_exception"
    assert error =~ "RuntimeError"
    refute error =~ "private provider data"
    assert_receive :closed
  end

  test "a failing observer keeps the committed reply trace for diagnosis" do
    entry = %{fields: [], module: FailedTracedObservation, trace: true}
    assert {:ok, run} = Run.start(entry, %{})

    assert %Run{
             status: :failed,
             state: nil,
             traces: %{0 => %{turn: %{status: :committed, reply: %{data: %{revision: "saved"}}}}}
           } = Run.complete(run)

    refute Process.alive?(run.state.agent)
  end

  test "a lost activation fails the same way with and without a trace" do
    for trace? <- [false, true] do
      entry = %{fields: [], module: FailedTracedObservation, trace: trace?}
      assert {:ok, run} = Run.start(entry, %{})
      assert :ok = Runtime.stop_agent(run.state.agent)

      assert %Run{
               status: :failed,
               state: nil,
               history: [{"Check the saved revision", [{"Error", ":noproc"}]}],
               traces: traces
             } = Run.complete(run)

      if trace? do
        assert %{0 => %{turn: %{status: :rejected, error: :noproc}}} = traces
      else
        assert traces == %{}
      end
    end
  end

  test "a caller timeout leaves the accepted turn unobserved in the trace" do
    Runtime.with_agent(Probe, fn agent ->
      owner = self()
      signal = Signal.new!("probe.hold", %{}, source: "/lab/observation-probe")
      turn_id = Jido.Id.uuid7()

      release = fn ->
        send(owner, {:held, self()})

        receive do
          :release -> :ok
        after
          1_000 -> raise "fixture did not release the action"
        end
      end

      task =
        Task.async(fn ->
          Trace.capture(Jido.Trace.new(), agent, signal,
            turn_id: turn_id,
            timeout: 250,
            context: %{release: release}
          )
        end)

      assert_receive {:held, worker}, 500
      {result, trace} = Task.await(task)
      send(worker, :release)

      read = Signal.new!("probe.read", %{}, source: "/lab/observation-probe")
      assert {:ok, %{revision: "saved"}} = Runtime.call(agent, read)
      assert %{agent: %{state: %{released: true}}} = AgentServer.snapshot(agent)
      assert result == {:error, :timeout}
      assert %{turn: %{status: :unknown, id: ^turn_id, error: :timeout, reply: nil}} = trace
    end)
  end

  test "an exception keeps the arguments of the failed provider call in its trace" do
    Runtime.with_agent(Probe, fn agent ->
      input = %{document: "lab-fixture-document"}
      signal = Signal.new!("probe.provider", input, source: "/lab/observation-probe")
      provider = fn -> raise "fixture provider crashed" end

      assert {{:ok, %{status: :failed}}, trace} =
               Trace.capture(Jido.Trace.new(), agent, signal, context: %{provider: provider})

      assert [%{name: "provider.read", input: ^input, status: :exception, output: nil}] =
               trace.calls
    end)
  end

  test "a traced signal keeps its incoming trace through the live turn" do
    Runtime.with_agent(Probe, fn agent ->
      incoming = Jido.Trace.new(trace_flags: "01", tracestate: "lab=fixture")
      signal = Signal.new!("probe.read", %{}, source: "/lab/observation-probe")
      {:ok, signal} = Signal.Context.put_trace(signal, incoming)

      assert {{:ok, %{reply: reply}}, trace} =
               Trace.capture(Jido.Trace.new(), agent, signal, [])

      assert trace.trace_id == incoming.trace_id
      assert trace.parent_span_id == incoming.span_id
      assert trace.span_id != incoming.span_id
      assert [%{name: "probe.read"}] = trace.actions

      assert %{trace_id: trace_id, trace_flags: "01", tracestate: "lab=fixture"} =
               Signal.Context.get_trace(reply)

      assert trace_id == incoming.trace_id
    end)
  end

  test "concurrent agents can use the same turn ID in independent captures" do
    runtime = __MODULE__.TraceRuntime
    start_supervised!({Jido, name: runtime, namespace: "lab/trace-tests"})

    Runtime.with_agent(Probe, fn first ->
      assert {:ok, second} = Jido.start_agent(runtime, Probe, id: Jido.Id.uuid7())
      assert :ok = AgentServer.await_ready(second)

      root = Jido.Trace.new()
      turn_id = Jido.Id.uuid7()
      owner = self()
      hold = Signal.new!("probe.hold", %{}, source: "/lab/observation-probe")
      read = Signal.new!("probe.read", %{}, source: "/lab/observation-probe")

      release = fn ->
        send(owner, {:held, self()})

        receive do
          :release -> :ok
        after
          1_000 -> raise "fixture did not release the action"
        end
      end

      task =
        Task.async(fn ->
          Trace.capture(root, first, hold, turn_id: turn_id, context: %{release: release})
        end)

      assert_receive {:held, worker}, 500

      try do
        assert {{:ok, _}, %{actions: [%{name: "probe.read"}]}} =
                 Trace.capture(root, second, read, turn_id: turn_id)
      after
        send(worker, :release)
      end

      assert {{:ok, _}, %{actions: [%{name: "probe.hold"}]}} = Task.await(task)
    end)
  end
end
