defmodule Jido.Lab.ChatBridgeTest do
  use ExUnit.Case, async: true

  @moduletag :lab_verification

  alias Jido.Lab.ChatBridge.Room

  test "the room, endpoints and Jido agent exit when the owner exits" do
    observer = self()

    owner =
      spawn(fn ->
        {:ok, room} = Room.start()
        send(observer, {:started, Room.snapshot(room)})

        receive do
          :close -> :ok
        end
      end)

    # Startup waits for the shared agent and its plugins to become ready.
    assert_receive {:started, snapshot}, 10_000

    processes =
      Enum.map(snapshot.processes, &elem(&1, 1)) ++
        Enum.map(snapshot.channels, fn {_, channel} -> channel.pid end)

    assert length(Enum.uniq(processes)) == 4
    refs = Enum.map(processes, &Process.monitor/1)
    send(owner, :close)

    for ref <- refs do
      assert_receive {:DOWN, ^ref, :process, _, _}, 10_000
    end
  end
end
