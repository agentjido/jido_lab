defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEditVerification do
  use ExUnit.Case, async: true

  alias Jido.AgentServer
  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEdit, as: Scenario
  alias __MODULE__.ModelFixture

  @tag :lab_verification
  test "preserve a concurrent edit" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "realm.file.edit_revision"
    assert evidence["Write result"] == "Stale revision"
    assert evidence["Competing edit"] == "Preserved"
    assert evidence["Requested fix"] == "Applied"
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "returns a stale write conflict to the model before a fresh read and retry" do
    assert {:ok, workspace} = Workspace.start()
    true = Process.register(self(), __MODULE__)

    try do
      verify_model_retry(workspace)
    after
      Workspace.close(workspace)
    end
  end

  defp verify_model_retry(workspace) do
    path = Workspace.target()
    initial = workspace.before[path]
    issue = Agent.request_signal!(%{input: PatchFixture.issue()})
    options = [context: %{jido_ai_inference_client: ModelFixture}, admission_timeout: 30_000]
    assert %AgentServer.Pending{} = pending = AgentServer.submit(workspace.agent, issue, options)

    assert_receive {:before_stale_write, revision, model, read_ref}, 15_000
    assert revision == initial.revision

    other_edit =
      String.replace(
        initial.content,
        "@moduledoc false",
        "@moduledoc \"Lookup helpers\"",
        global: false
      )

    assert {:ok, _} = Workspace.write(workspace, path, other_edit)
    assert {:ok, competing} = Workspace.read(workspace, path)
    assert competing.revision != revision
    send(model, {:continue, read_ref})

    assert_receive {:after_stale_write, conflict, model, conflict_ref}, 15_000
    assert conflict["message"] =~ "conflict"
    assert Workspace.read(workspace, path) == {:ok, competing}
    send(model, {:continue, conflict_ref})

    assert {:ok,
            %{reply: %{data: %{status: :completed, request_id: request, tool_attempts: attempts}}}} =
             AgentServer.await(pending, 30_000)

    assert request == issue.id
    assert [first_read, stale_write, fresh_read, fresh_write] = attempts
    assert %{tool_name: "read", status: :ok, output: %{"revision" => ^revision}} = first_read
    assert %{tool_name: "edit", status: :error, input: %{"revision" => ^revision}} = stale_write
    fresh_revision = competing.revision

    assert %{tool_name: "read", status: :ok, output: %{"revision" => ^fresh_revision}} =
             fresh_read

    assert %{tool_name: "edit", status: :ok, input: %{"revision" => ^fresh_revision}} =
             fresh_write

    assert {:ok, files} = Workspace.observe(workspace)
    assert files[path].content == PatchFixture.apply_fix(other_edit)
    assert files[path].revision != fresh_revision
    assert Map.delete(files, path) == Map.delete(workspace.before, path)
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    alias Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEditVerification, as: Verification

    defp reply(%{role: :user}), do: read("first-read")

    defp reply(%{name: "read", tool_call_id: "first-read", content: [%{text: text}]}) do
      with {:ok, %{"path" => path, "revision" => revision}} <- Jason.decode(text),
           :ok <- hold(:before_stale_write, revision) do
        edit("stale-write", path, revision)
      end
    end

    defp reply(%{name: "edit", tool_call_id: "stale-write", content: [%{text: text}]}) do
      with {:ok, %{"status" => "error", "error" => %{"message" => message} = error}} <-
             Jason.decode(text),
           true <- String.contains?(message, "conflict"),
           :ok <- hold(:after_stale_write, error) do
        read("fresh-read")
      else
        _ -> {:error, :expected_stale_write_conflict}
      end
    end

    defp reply(%{name: "read", tool_call_id: "fresh-read", content: [%{text: text}]}) do
      with {:ok, %{"path" => path, "revision" => revision}} <- Jason.decode(text) do
        edit("fresh-write", path, revision)
      end
    end

    defp reply(%{name: "edit", tool_call_id: "fresh-write"}), do: {:text, "Retry complete."}
    defp reply(_message), do: {:error, :unexpected_fixture_turn}

    defp read(id), do: {:tool, id, "read", %{path: Workspace.target()}}

    defp edit(id, path, revision) do
      {:tool, id, "edit",
       %{
         path: path,
         revision: revision,
         old_text: "value -> value || default",
         new_text: "value -> value"
       }}
    end

    defp hold(phase, evidence) do
      ref = make_ref()

      send(Process.whereis(Verification), {phase, evidence, self(), ref})

      receive do
        {:continue, ^ref} -> :ok
      after
        15_000 -> {:error, :observer_did_not_resume_inference}
      end
    end
  end
end
