defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMMultiFileConflictVerification do
  use ExUnit.Case, async: true

  alias Jido.AgentServer
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMMultiFileConflict, as: Scenario
  alias Jido.Lab.Run
  alias __MODULE__.{ModelFixture, PausingPlacement}

  @definition "lib/req_llm/options.ex"
  @caller "lib/req_llm.ex"

  @tag :lab_verification
  test "a conflict restores the first write and a fresh patch preserves the host edit" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Malformed patch"] == "Rejected before edits"
    assert evidence["Conflict"] == "lib/req_llm.ex"
    assert evidence["Restored file"] == "lib/req_llm/options.ex"
    assert evidence["Host edit"] == "Preserved"
    assert evidence["Files changed"] == 2
    assert evidence["Other files"] == "Unchanged"
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "a model patch reports the changed definition when rollback cannot restore it" do
    assert {:ok, workspace} =
             Scenario.setup(%{}, session: [provider: {PausingPlacement, self()}])

    try do
      verify_model_rollback(workspace)
    after
      Workspace.close(workspace)
    end
  end

  defp verify_model_rollback(workspace) do
    signal = Agent.request_signal!(%{input: "Rename the fallback option across both files."})
    opts = [context: %{jido_ai_inference_client: ModelFixture}, admission_timeout: 30_000]
    assert %AgentServer.Pending{} = pending = AgentServer.submit(workspace.agent, signal, opts)

    assert_receive {:definition_written, written_revision, worker, ref}, 15_000

    assert {:ok, %{content: written, revision: ^written_revision}} =
             Workspace.read(workspace, @definition)

    assert written =~ "on_missing: :none"
    definition = String.replace(written, ":none", ":default")
    caller = String.replace(workspace.before[@caller].content, ":error", ":skip")
    assert {:ok, _} = Workspace.write(workspace, @definition, definition)
    assert {:ok, _} = Workspace.write(workspace, @caller, caller)

    assert {:ok, %{content: ^definition, revision: competing_revision}} =
             Workspace.read(workspace, @definition)

    refute competing_revision == written_revision
    send(worker, {:continue, ref})

    assert {:ok, %{reply: %{data: %{status: :completed, tool_attempts: attempts}}}} =
             AgentServer.await(pending, 30_000)

    assert [definition_read, caller_read, patch] = attempts
    assert definition_read.output["revision"] == workspace.before[@definition].revision
    assert caller_read.output["revision"] == workspace.before[@caller].revision

    assert %{
             tool_name: "apply_patch_set",
             status: :ok,
             output: %{
               "status" => "rollback_conflict",
               "path" => @caller,
               "reason" => ":conflict",
               "restored" => [],
               "unresolved" => [@definition]
             }
           } = patch

    assert {:ok, files} = Workspace.observe(workspace)
    assert %{content: ^definition, revision: ^competing_revision} = files[@definition]
    assert files[@caller].content == caller

    assert Map.drop(files, [@caller, @definition]) ==
             Map.drop(workspace.before, [@caller, @definition])
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    @definition "lib/req_llm/options.ex"
    @caller "lib/req_llm.ex"

    @impl true
    def generate_text(model, context, _opts) do
      Jido.Lab.Inference.Fixture.generate_text(model, context, &reply(&1, context.messages))
    end

    defp reply(%{role: :user}), do: {:tool, "definition", "read", %{path: @definition}}
    defp reply(_), do: {:error, :unexpected_model_request}

    defp reply(%{tool_call_id: "definition"}, _messages),
      do: {:tool, "caller", "read", %{path: @caller}}

    defp reply(%{tool_call_id: "caller"}, messages) do
      edits =
        for %{role: :tool, name: "read", content: [%{text: text}]} <- messages do
          %{"path" => path, "revision" => revision, "content" => original} = Jason.decode!(text)

          %{
            path: path,
            revision: revision,
            content: String.replace(original, "fallback", "on_missing")
          }
        end

      {:tool, "apply_patch_set", %{edits: edits}}
    end

    defp reply(%{name: "apply_patch_set", content: [%{text: text}]}, _messages) do
      case Jason.decode(text) do
        {:ok, %{"status" => "rollback_conflict", "unresolved" => [@definition]}} ->
          {:text, "The definition needs review."}

        _ ->
          {:error, :expected_unresolved_definition}
      end
    end

    defp reply(message, _messages), do: reply(message)
  end

  defmodule PausingPlacement do
    @behaviour Jido.Realm.Provider
    @behaviour Jido.Realm.FileBackend

    alias Jido.Realm.{Memory, Placement}

    @definition "lib/req_llm/options.ex"

    @impl Jido.Realm.Provider
    def open(observer) do
      with {:ok, %{binding: {Memory, store}} = lease} <- Placement.open(:memory) do
        {:ok, %{lease | binding: {__MODULE__, {store, observer}}}}
      end
    end

    @impl Jido.Realm.Provider
    def close(%{binding: {__MODULE__, {store, _}}} = lease, _) do
      Placement.close(%{lease | binding: {Memory, store}}, :memory)
    end

    @impl Jido.Realm.FileBackend
    def run({store, observer}, :replace_text, @definition, {_, old, new} = input) do
      with {:ok, %{revision: revision}} = result <-
             Memory.run(store, :replace_text, @definition, input) do
        if String.contains?(old, "fallback:") and String.contains?(new, "on_missing:") do
          ref = make_ref()
          send(observer, {:definition_written, revision, self(), ref})

          receive do
            {:continue, ^ref} -> result
          after
            15_000 -> {:error, :unknown}
          end
        else
          result
        end
      end
    end

    def run({store, _}, operation, path, input), do: Memory.run(store, operation, path, input)
  end
end
