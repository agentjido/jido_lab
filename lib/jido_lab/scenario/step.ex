defmodule Jido.Lab.Scenario.Step do
  @moduledoc """
  One signal to a running agent and a callback that checks the result.

  The setup callback puts the running agent under `:agent` in the run state.
  Declare a Jido signal, or pair its type with data or a function of the
  run state. That function can return data or build the full signal with a
  package constructor. The observer can check the reply or read effects
  through a separate interface. Set `observe_error` to check an expected
  error from the call. Call options can also come from run state.
  """

  alias Jido.Lab.{Evidence, Runtime, Scenario}
  alias Jido.Lab.Scenario.Trace
  alias Jido.Signal

  @type signal_input :: Signal.t() | {String.t(), map() | (map() -> map() | Signal.t())}
  @type observer :: (map(), term() -> {:ok, map(), Scenario.evidence()} | {:error, term()})

  @type t :: %__MODULE__{
          label: String.t(),
          signal: signal_input(),
          call_options: keyword() | (map() -> keyword()),
          observe: observer(),
          observe_error: observer() | nil
        }

  @enforce_keys [:label, :signal, :observe]
  defstruct @enforce_keys ++ [call_options: [], observe_error: nil]

  @doc false
  def label(%__MODULE__{label: label}), do: label
  def label({label, _operation}), do: label

  @doc false
  def signal_type(%__MODULE__{signal: %Signal{type: type}}), do: type
  def signal_type(%__MODULE__{signal: {type, _payload}}), do: type
  def signal_type({_label, _operation}), do: nil

  @doc false
  def run(%__MODULE__{} = step, %{agent: agent} = state) do
    with {:ok, signal} <- build_signal(step.signal, state),
         result = Runtime.call(agent, signal, resolve(step.call_options, state)) do
      finish(step, state, signal, result)
    end
  end

  @doc false
  def run_traced(%__MODULE__{} = step, %{agent: agent} = state, root) do
    case build_signal(step.signal, state) do
      {:ok, signal} ->
        {result, trace} = Trace.capture(root, agent, signal, resolve(step.call_options, state))
        {finish(step, state, signal, Runtime.reply(result)), trace}

      {:error, _} = error ->
        {error, nil}
    end
  end

  defp finish(step, state, signal, result) do
    with {:ok, state, evidence} <- observe(step, state, result) do
      {:ok, state, record_signal(evidence, signal.type)}
    end
  end

  defp observe(step, state, {:ok, reply}), do: step.observe.(state, reply)

  defp observe(%{observe_error: callback}, state, {:error, reason}) when is_function(callback, 2),
    do: callback.(state, reason)

  defp observe(_step, _state, {:error, _} = error), do: error

  defp build_signal(%Signal{} = signal, _state), do: {:ok, signal}

  defp build_signal({type, input}, state) do
    case resolve(input, state) do
      %Signal{type: ^type} = signal -> {:ok, signal}
      %Signal{type: actual} -> {:error, {:unexpected_signal_type, type, actual}}
      data -> Signal.new(type, data, source: "/lab/scenario")
    end
  end

  defp resolve(callback, state) when is_function(callback, 1), do: callback.(state)
  defp resolve(value, _state), do: value

  defp record_signal(%Evidence{} = evidence, type) do
    %{evidence | values: record_signal(evidence.values, type)}
  end

  defp record_signal(values, type), do: [{"Input signal", type} | values]
end
