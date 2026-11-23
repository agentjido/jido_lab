defmodule Jido.Lab.SignalStep do
  @moduledoc "Runs declared signal exchanges against a fixture and checks their observed replies."

  alias Jido.Lab.Evidence
  alias Jido.Signal

  @type exchange :: %{
          required(:label) => String.t(),
          required(:input) => map(),
          required(:signal) => String.t(),
          required(:reply) => %{required(String.t()) => String.t()}
        }
  @type t :: %__MODULE__{
          via: String.t(),
          exchanges: [exchange()],
          deliver: (term(), map() -> {:ok, Signal.t(), map()} | {:error, term()}),
          source: Evidence.source()
        }

  @enforce_keys [:via, :exchanges, :deliver, :source]
  defstruct @enforce_keys

  @doc false
  def run(%__MODULE__{} = step, state) do
    step.exchanges
    |> Enum.reduce_while({:ok, []}, fn exchange, {:ok, checked} ->
      with {:ok, signal, reply} <- step.deliver.(state, exchange.input),
           :ok <- verify(exchange, signal, reply) do
        {:cont, {:ok, [evidence(exchange, signal, reply) | checked]}}
      else
        {:error, reason} -> {:halt, {:error, {exchange.label, reason}}}
      end
    end)
    |> case do
      {:ok, checked} ->
        {:ok, state,
         %Evidence{
           source: step.source,
           values: [{"Ingress", step.via} | checked |> Enum.reverse() |> List.flatten()]
         }}

      error ->
        error
    end
  end

  defp verify(exchange, signal, reply) do
    expected = {exchange.signal, exchange.reply}
    actual = {signal.type, Map.take(reply, Map.keys(exchange.reply))}

    if actual == expected, do: :ok, else: {:error, {:unexpected_exchange, expected, actual}}
  end

  defp evidence(%{label: label, reply: expected}, signal, reply) do
    [
      {"#{label} input signal", signal.type},
      {"#{label} signal payload", Jason.encode!(signal.data, pretty: true)},
      {"#{label} expected reply", Jason.encode!(expected, pretty: true)},
      {"#{label} observed reply",
       Jason.encode!(Map.take(reply, Map.keys(expected)), pretty: true)}
    ]
  end
end
