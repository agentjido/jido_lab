defmodule Jido.Lab.Journeys.TeamCommunication.MemoryStore do
  @moduledoc "Binds a live recall to the conversation on the running agent."

  @behaviour Jido.Memory.Store
  alias Jido.Memory.Store.ETS

  def child_spec(_opts), do: Supervisor.child_spec({ETS, name: __MODULE__}, id: __MODULE__)

  @impl true
  def validate_config(config) when config == %{}, do: :ok

  @impl true
  def recall(%{}, collection, filters, limit, %{agent_state: %{run: run, room: room}}) do
    ETS.recall(binding(run, room), collection, filters, limit, %{})
  end

  def binding(run, room), do: %{name: __MODULE__, scope: run <> "/" <> room}

  def put(run, room, value, signal_id) do
    ETS.put(__MODULE__, binding(run, room).scope, :evidence, %{
      key: "source",
      value: value,
      source_signal_id: signal_id
    })
  end

  def delete(run, room), do: ETS.delete(__MODULE__, binding(run, room).scope, :evidence, "source")
end
