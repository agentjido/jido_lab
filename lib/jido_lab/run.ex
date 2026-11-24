defmodule Jido.Lab.Run do
  @moduledoc "Progress and evidence for a single manually driven scenario."

  alias Jido.Lab.{Scenario, SignalStep}
  alias Jido.Lab.Scenario.Step

  @history_limit 50
  defstruct [:module, :state, :status, :trace_root, next: 0, history: [], traces: %{}]

  def running?(%__MODULE__{status: :running}), do: true
  def running?(_run), do: false

  def start(entry, params) do
    with {:ok, config} <- Scenario.validate(entry.fields, params),
         {:ok, state} <- entry.module.setup(config) do
      root = if entry[:trace], do: Jido.Trace.new()
      run = %__MODULE__{module: entry.module, state: state, status: :running, trace_root: root}
      {:ok, if(entry.module.steps() == [], do: finish(run, :passed), else: run)}
    end
  end

  def step(%__MODULE__{status: :running} = run) do
    steps = run.module.steps()
    step = Enum.fetch!(steps, run.next)
    label = Step.label(step)

    {result, run} = check_step(step, run)

    case result do
      :await_command ->
        run

      {:ok, state, evidence} ->
        advanced = record(%{run | state: state, next: run.next + 1}, label, evidence)
        if advanced.next == length(steps), do: finish(advanced, :passed), else: advanced

      {:error, reason} ->
        fail_step(run, label, reason)

      unexpected ->
        fail_step(run, label, {:invalid_step_result, unexpected})
    end
  end

  def step(run), do: run

  def complete(%__MODULE__{status: :running} = run) do
    case step(run) do
      ^run -> run
      next -> complete(next)
    end
  end

  def complete(run), do: run

  def command(%__MODULE__{status: :running} = run, id) do
    case List.keyfind(run.module.commands(), id, 0) do
      {^id, label, operation} ->
        case operation.(run.state) do
          {:ok, state, evidence} -> record(%{run | state: state}, label, evidence)
          {:error, reason} -> record(run, label, error(reason))
        end

      nil ->
        run
    end
  end

  def command(run, _id), do: run

  def stop(%__MODULE__{status: :running} = run), do: finish(run, :stopped)
  def stop(run), do: run

  defp check_step(%Step{} = step, %{trace_root: %Jido.Trace{} = root} = run) do
    case check(fn -> Step.capture(step, run.state, root) end) do
      {:ok, trace, observe} -> {check(observe), put_in(run.traces[run.next], trace)}
      {:error, _} = error -> {error, run}
    end
  end

  defp check_step(step, run), do: {check(fn -> perform(step, run.state) end), run}

  defp check(work, phase \\ :step_exception) do
    work.()
  rescue
    error ->
      [{module, function, _args, location} | _] = __STACKTRACE__
      {:error, {phase, error.__struct__, module, function, location[:line]}}
  end

  defp perform(%Step{} = step, state), do: Step.run(step, state)
  defp perform({_label, %SignalStep{} = step}, state), do: SignalStep.run(step, state)
  defp perform({_label, operation}, state), do: operation.(state)

  defp fail_step(run, label, reason) do
    run |> record(label, error(reason)) |> finish(:failed)
  end

  defp finish(run, status) do
    case check(fn -> run.module.close(run.state) end, :cleanup_exception) do
      :ok ->
        %{run | status: status, state: nil}

      {:error, reason} ->
        fail_cleanup(run, reason)

      unexpected ->
        fail_cleanup(run, {:invalid_cleanup_result, unexpected})
    end
  end

  defp fail_cleanup(run, reason) do
    record(%{run | status: :failed}, "Close run resources", error(reason))
  end

  defp record(run, label, evidence) do
    %{run | history: Enum.take([{label, evidence} | run.history], @history_limit)}
  end

  defp error(reason), do: [{"Error", inspect(reason, limit: 8, printable_limit: 512)}]
end
