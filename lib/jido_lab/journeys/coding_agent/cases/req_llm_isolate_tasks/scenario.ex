defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasks do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../workspace.ex", "../../fixtures/map_access.ex.txt"],
    definition: %{
      id: "req-llm-isolate-tasks",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "realm(:work"},
      summary: "Edit the same path in separate Realm sessions and close one independently.",
      packages: ~w(jido jido_realm),
      fixture:
        "Two Coding Agent instances with identical ReqLLM fixtures in separate memory Realms"
    }

  @impl true
  def setup(_inputs) do
    with {:ok, first} <- Workspace.start(grants: [:read, :write, :close]) do
      case Workspace.start() do
        {:ok, second} ->
          {:ok, %{agent: first.agent, first: first, second: second}}

        {:error, _} = error ->
          Workspace.close(first)
          error
      end
    end
  end

  @impl true
  def steps do
    path = Workspace.target()
    read = {"realm.file.read_revision", %{realm: :work, path: path}}

    [
      %Step{label: "Read the first task's file", signal: read, observe: &observe_first/2},
      %Step{
        label: "Edit only the first task's file",
        signal: {"realm.file.edit_revision", &edit(&1.read, "first")},
        observe: &verify_first_edit/2
      },
      %Step{
        label: "Read the second task's original file",
        signal: read,
        observe: &observe_second/2
      },
      %Step{
        label: "Edit only the second task's file",
        signal: {"realm.file.edit_revision", &edit(&1.read, "second")},
        observe: &verify_second_edit/2
      },
      %Step{
        label: "Close the first task's Realm",
        signal: {"realm.close", %{realm: :work}},
        observe: &verify_close/2
      },
      %Step{label: "Read from the remaining Realm", signal: read, observe: &verify_remaining/2}
    ]
  end

  @impl true
  def close(%{first: first, second: second}) do
    try do
      Workspace.close(first)
    after
      Workspace.close(second)
    end
  end

  defp observe_first(state, reply) do
    path = Workspace.target()

    with true <- state.first.id != state.second.id and state.first.agent != state.second.agent,
         true <- reply == state.first.before[path] and reply == state.second.before[path],
         {:ok, ^reply} <- Workspace.read(state.first, path) do
      {:ok, Map.put(state, :read, reply),
       [
         {"First Realm", state.first.id},
         {"Second Realm", state.second.id},
         {"Initial revision", reply.revision}
       ]}
    else
      _ -> {:error, :expected_two_realms_with_the_same_fixture}
    end
  end

  defp verify_first_edit(state, %{operation: :edit_revision, path: path}) do
    expected = edit(state.read, "first").content
    original = state.second.before[path]

    with {:ok, %{content: ^expected} = first_file} <- Workspace.read(state.first, path),
         true <- first_file.revision != original.revision,
         {:ok, ^original} <- Workspace.read(state.second, path) do
      {:ok, Map.merge(state, %{agent: state.second.agent, first_file: first_file}),
       [
         {"First task revision", first_file.revision},
         {"Second task", "Original revision preserved"}
       ]}
    else
      _ -> {:error, :first_edit_crossed_realm_boundary}
    end
  end

  defp observe_second(state, reply) do
    if reply == state.second.before[Workspace.target()] do
      {:ok, %{state | read: reply}, [{"Second task read", reply.revision}]}
    else
      {:error, :second_task_read_wrong_revision}
    end
  end

  defp verify_second_edit(state, %{operation: :edit_revision, path: path}) do
    expected = edit(state.read, "second").content
    first_file = state.first_file

    with {:ok, %{content: ^expected} = second_file} <- Workspace.read(state.second, path),
         true <- second_file.revision not in [state.read.revision, first_file.revision],
         {:ok, ^first_file} <- Workspace.read(state.first, path) do
      {:ok, Map.merge(state, %{agent: state.first.agent, second_file: second_file}),
       [{"Second task revision", second_file.revision}, {"First task", "Own edit preserved"}]}
    else
      _ -> {:error, :second_edit_crossed_realm_boundary}
    end
  end

  defp verify_close(state, %{realm: :work}) do
    case Workspace.read(state.first, Workspace.target()) do
      {:error, :session_closed} ->
        {:ok, %{state | agent: state.second.agent}, [{"Closed Realm", state.first.id}]}

      result ->
        {:error, {:first_realm_did_not_close, result}}
    end
  end

  defp verify_remaining(%{second_file: file} = state, reply) when reply == file do
    with {:ok, ^file} <- Workspace.read(state.second, Workspace.target()) do
      {:ok, state, [{"Remaining Realm", state.second.id}, {"Remaining revision", file.revision}]}
    else
      _ -> {:error, :remaining_realm_changed}
    end
  end

  defp verify_remaining(_state, _reply), do: {:error, :remaining_agent_read_wrong_revision}

  defp edit(file, task) do
    %{
      realm: :work,
      path: Workspace.target(),
      revision: file.revision,
      content: file.content <> "\n# Edit from the #{task} task\n"
    }
  end
end
