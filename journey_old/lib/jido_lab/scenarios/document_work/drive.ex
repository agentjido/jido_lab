defmodule Jido.Lab.EveTemplates.EveVercelDrivesStarter.Drive do
  alias Jido.Realm.Memory

  @source "rollout.txt"
  @note "rollout-review.md"

  def source, do: @source
  def note, do: @note

  def with_drive(initial, run) do
    with {:ok, files} <- Memory.start_link() do
      try do
        :ok = Memory.run(files, :create, @source, initial)
        {:ok, drive} = Agent.start_link(fn -> %{files: files, writes: []} end)

        try do
          run.(drive)
        after
          Agent.stop(drive)
        end
      after
        Agent.stop(files)
      end
    end
  end

  def with_snapshot(drive, run) do
    content = Agent.get(drive, &capture(&1.files))

    with {:ok, snapshot} <- Memory.start_link() do
      try do
        Enum.each(content, fn {path, bytes} ->
          :ok = Memory.run(snapshot, :create, path, bytes)
        end)

        run.(snapshot)
      after
        Agent.stop(snapshot)
      end
    end
  end

  def advance(drive, text), do: Agent.get(drive, &Memory.run(&1.files, :edit, @source, text))

  def publish(drive, %{revision: revision, note: body}) do
    Agent.get_and_update(drive, fn state ->
      {:ok, %{revision: head}} = Memory.run(state.files, :read_revision, @source, nil)

      case Memory.run(state.files, :read, @note, nil) do
        {:ok, ^body} ->
          {{:ok, :replayed}, state}

        {:error, :not_found} when head == revision ->
          :ok = Memory.run(state.files, :create, @note, body)
          {{:ok, :saved}, %{state | writes: [{@note, revision} | state.writes]}}

        {:error, :not_found} ->
          {{:ok, :stale_source}, state}

        {:ok, _different_body} ->
          {{:ok, :note_exists}, state}
      end
    end)
  end

  def observe(drive) do
    Agent.get(drive, fn state ->
      {:ok, head} = Memory.run(state.files, :read_revision, @source, nil)
      %{head: head, files: capture(state.files), writes: Enum.reverse(state.writes)}
    end)
  end

  defp capture(store) do
    {:ok, %{entries: entries}} = Memory.run(store, :list, ".", nil)

    Map.new(entries, fn %{path: path} ->
      {:ok, bytes} = Memory.run(store, :read, path, nil)
      {path, bytes}
    end)
  end
end
