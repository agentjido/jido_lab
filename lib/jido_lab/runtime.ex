defmodule Jido.Lab.Runtime do
  @moduledoc "The shared Jido instance for short-lived and interactive Lab agents."

  @doc "Starts an agent, waits for readiness, and stops it when the callback returns."
  def with_agent(module, run, opts \\ []) do
    with {:ok, agent} <- start_agent(module, opts) do
      try do
        run.(agent)
      after
        stop_agent(agent)
      end
    end
  end

  @doc "Starts a ready agent that the caller stops at the end of the run."
  def start_agent(definition, opts \\ []) do
    opts =
      if is_atom(definition), do: Keyword.put_new_lazy(opts, :id, &Jido.Id.uuid7/0), else: opts

    with {:ok, agent} <- Jido.start_agent(__MODULE__, definition, opts) do
      case Jido.AgentServer.await_ready(agent) do
        :ok ->
          {:ok, agent}

        {:error, _reason} = error ->
          stop_agent(agent)
          error
      end
    end
  end

  @doc "Stops a Lab agent. An agent that has already stopped requires no cleanup."
  def stop_agent(agent) do
    case Jido.stop_agent(__MODULE__, agent) do
      {:error, :not_found} -> :ok
      result -> result
    end
  end

  @doc "Calls a ready agent with a signal and returns the committed reply data."
  def call(agent, %Jido.Signal{} = signal, opts \\ []) do
    agent |> call_turn(signal, opts) |> reply()
  end

  @doc false
  def call_turn(agent, %Jido.Signal{} = signal, opts) do
    Jido.AgentServer.call(agent, signal, opts)
  catch
    :exit, {reason, {:gen_statem, :call, _}} when is_atom(reason) -> {:error, reason}
  end

  def reply({:ok, %{status: :committed, reply: %Jido.Signal{data: data}}}), do: {:ok, data}
  def reply({:ok, %{status: :failed, error: reason}}), do: {:error, reason}
  def reply({:ok, turn}), do: {:error, {:unexpected_turn, turn}}
  def reply({:error, _reason} = error), do: error
end
