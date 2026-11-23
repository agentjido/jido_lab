defmodule Jido.Lab.Run do
  @moduledoc "Progress and evidence for a single manually driven scenario."

  alias Jido.Lab.{Scenario, SignalStep}

  @history_limit 50
  defstruct [:module, :state, :status, next: 0, history: []]

  def running?(%__MODULE__{status: :running}), do: true
  def running?(_run), do: false

  def start(entry, params) do
    with {:ok, config} <- Scenario.validate(entry.fields, params),
         {:ok, state} <- entry.module.setup(config) do
      run = %__MODULE__{module: entry.module, state: state, status: :running}
      {:ok, if(entry.module.steps() == [], do: finish(run, :passed), else: run)}
    end
  end

  def step(%__MODULE__{status: :running} = run) do
    steps = run.module.steps()
    {label, operation} = Enum.fetch!(steps, run.next)

    case perform(operation, run.state) do
      {:ok, state, evidence} ->
        advanced = record(%{run | state: state, next: run.next + 1}, label, evidence)
        if advanced.next == length(steps), do: finish(advanced, :passed), else: advanced

      {:error, reason} ->
        run |> record(label, error(reason)) |> finish(:failed)
    end
  end

  def step(run), do: run

  def complete(%__MODULE__{status: :running} = run), do: run |> step() |> complete()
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

  defp perform(%SignalStep{} = step, state), do: SignalStep.run(step, state)
  defp perform(operation, state), do: operation.(state)

  defp finish(run, status) do
    case run.module.close(run.state) do
      :ok ->
        %{run | status: status, state: nil}

      {:error, reason} ->
        record(%{run | status: :failed}, "Close run resources", error(reason))
    end
  end

  defp record(run, label, evidence) do
    %{run | history: Enum.take([{label, evidence} | run.history], @history_limit)}
  end

  defp error(reason), do: [{"Error", inspect(reason, limit: 8, printable_limit: 512)}]
end
