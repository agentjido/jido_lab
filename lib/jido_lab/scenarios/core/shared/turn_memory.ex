defmodule Jido.Lab.TurnMemory do
  @moduledoc "Runs the Turn Memory fixtures in a dedicated durable Jido instance."

  alias Jido.Session
  alias Jido.Lab.TurnMemory.{IncidentAgent, OfflineClient}

  def runtime_child do
    {Jido,
     name: __MODULE__,
     namespace: "jido-lab/turn-memory",
     persistence: {Jido.Persistence.ETS, table: :jido_lab_turn_memory}}
  end

  def with_agent(run) do
    with {:ok, address} <- Jido.agent_address(__MODULE__, Jido.Id.uuid7()),
         {:ok, ^address} <- Jido.create_agent(__MODULE__, address, IncidentAgent) do
      try do
        with {:ok, server} <- Jido.activate_agent(__MODULE__, address) do
          run.(address, server)
        end
      catch
        :exit, {:timeout, _call} -> {:error, :fixture_timed_out}
      after
        Jido.stop_agent(__MODULE__, address.id)
        Jido.delete_agent(__MODULE__, address)
      end
    end
  end

  def request(input, %Session{} = session) do
    {IncidentAgent.request_signal!(%{input: input}),
     %{jido_ai_inference_client: OfflineClient, jido_ai_session: Session.encode(session)}}
  end

  def reply_topic(turn_id), do: "lab:turn-memory:" <> turn_id
end
