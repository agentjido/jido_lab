defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasksVerification do
  use ExUnit.Case, async: true

  alias Jido.AgentServer
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasks, as: Scenario
  alias Jido.Lab.{Run, Runtime}
  alias __MODULE__.ModelFixture

  @tag :lab_verification
  test "writes and closure stay in the Realm owned by each task" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{first: first, second: second} = run.state
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Closed Realm"] == first.id
    assert evidence["Remaining Realm"] == second.id
    assert evidence["Remaining revision"] == evidence["Second task revision"]
    assert evidence["Remaining revision"] != evidence["First task revision"]
    refute Process.alive?(first.session)
    refute Process.alive?(second.session)
  end

  @tag :lab_verification
  test "overlapping model turns with identical tool IDs stay in separate Realms" do
    assert {:ok, state} = Scenario.setup(%{})
    true = Process.register(self(), __MODULE__)

    try do
      verify_overlap(state)
    after
      Scenario.close(state)
    end
  end

  defp verify_overlap(%{first: first, second: second}) do
    path = Workspace.target()
    initial = first.before[path]
    assert second.before[path] == initial

    first_turn = submit_edit(first, "first")
    second_turn = submit_edit(second, "second")

    assert_receive {:at_edit, "first", first_model, first_ref, first_revision}, 15_000
    assert_receive {:at_edit, "second", second_model, second_ref, second_revision}, 15_000
    assert first_revision == initial.revision
    assert second_revision == initial.revision
    refute first_model == second_model

    send(first_model, {:continue, first_ref})
    first_edit = confirm_edit(first, first_turn, "first")
    assert Workspace.read(second, path) == {:ok, initial}

    close = Jido.Signal.new!("realm.close", %{realm: :work}, source: "/lab/coding-agent/test")
    assert {:ok, %{realm: :work}} = Runtime.call(first.agent, close, timeout: 30_000)
    assert Workspace.read(first, path) == {:error, :session_closed}

    send(second_model, {:continue, second_ref})
    second_edit = confirm_edit(second, second_turn, "second")
    refute second_edit.revision == first_edit.revision
  end

  defp submit_edit(workspace, task) do
    signal = Agent.request_signal!(%{input: task})
    opts = [context: %{jido_ai_inference_client: ModelFixture}, admission_timeout: 30_000]
    assert %AgentServer.Pending{} = pending = AgentServer.submit(workspace.agent, signal, opts)
    {signal.id, pending}
  end

  defp confirm_edit(workspace, {request, pending}, task) do
    assert {:ok,
            %{
              reply: %{
                data: %{status: :completed, request_id: ^request, tool_attempts: [read, edit]}
              }
            }} = AgentServer.await(pending, 30_000)

    assert %{tool_name: "read", tool_call_id: "shared-read", status: :ok} = read
    assert %{tool_name: "edit", tool_call_id: "shared-edit", status: :ok} = edit
    path = Workspace.target()
    assert {:ok, files} = Workspace.observe(workspace)
    assert %{content: content} = file = files[path]

    expected =
      String.replace(workspace.before[path].content, "@moduledoc false", "@moduledoc \"#{task}\"",
        global: false
      )

    assert content == expected
    assert Map.delete(files, path) == Map.delete(workspace.before, path)
    file
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    alias Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasksVerification, as: Verification

    @impl true
    def generate_text(model, context, _options) do
      %{content: [%{text: task}]} = Enum.find(context.messages, &(&1.role == :user))
      Jido.Lab.Inference.Fixture.generate_text(model, context, &reply(&1, task))
    end

    defp reply(%{role: :user}), do: {:tool, "shared-read", "read", %{path: Workspace.target()}}
    defp reply(_message), do: {:error, :unexpected_fixture_turn}

    defp reply(%{tool_call_id: "shared-read", content: [%{text: text}]}, task) do
      %{"path" => path, "revision" => revision} = Jason.decode!(text)
      ref = make_ref()
      send(Process.whereis(Verification), {:at_edit, task, self(), ref, revision})

      receive do
        {:continue, ^ref} ->
          {:tool, "shared-edit", "edit",
           %{
             path: path,
             revision: revision,
             old_text: "@moduledoc false",
             new_text: "@moduledoc \"#{task}\""
           }}
      after
        15_000 -> {:error, :other_task_did_not_reach_barrier}
      end
    end

    defp reply(%{tool_call_id: "shared-edit"}, _task), do: {:text, "Edit complete."}
    defp reply(message, _task), do: reply(message)
  end
end
