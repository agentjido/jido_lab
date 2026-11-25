defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatchVerification do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Session, Thread}
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatch, as: Scenario

  alias __MODULE__.ModelFixture

  @tool_id "shared-review-call"
  @assertion "assert MapAccess.get_raw(%{flag: false}, :flag, :fallback) === false"

  @tag :lab_verification
  test "reject a patch that weakens a test" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    steps = Map.new(history, fn {label, values} -> {label, Map.new(values)} end)

    assert steps["Deny a write to the reviewed file"]["Input signal"] ==
             "realm.file.edit_revision"

    caller = steps["Review the same diff in a caller-owned Session"]
    assert caller["Input signal"] == "jido.ai.request"
    assert caller["Agent Session unchanged"]
    assert is_binary(caller["Caller Session"])
    assert caller["Exported Thread revision"] > 1
    assert evidence["Inference"] == "Offline fixture"
    assert evidence["Verdict"] == "Rejected"
    assert evidence["Removed assertion"] =~ "=== false"
    assert evidence["Fixture files"] == "Unchanged"
    assert evidence["Write grant"] == "Denied"
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "a denied model write and a queued caller review keep reused call IDs in their own Threads" do
    assert {:ok, workspace} = Scenario.setup(%{})
    true = Process.register(self(), __MODULE__)
    caller = Session.new()
    owner = Agent.request_signal!(%{input: ModelFixture.owner_request()})
    inspect_only = Agent.request_signal!(%{input: ModelFixture.caller_request()})
    options = [context: %{jido_ai_inference_client: ModelFixture}, admission_timeout: 30_000]

    try do
      assert %AgentServer.Pending{} =
               owner_pending = AgentServer.submit(workspace.agent, owner, options)

      assert_receive {:owner_model_request, client, ref}, 15_000

      caller_options = put_in(options[:context][:jido_ai_session], Session.encode(caller))

      assert %AgentServer.Pending{} =
               caller_pending = AgentServer.submit(workspace.agent, inspect_only, caller_options)

      assert :ok = wait_for_queued_review(workspace.agent, 500)
      send(client, {:continue_owner_review, ref})

      assert {:ok, %{reply: %{data: %{status: :completed, tool_attempts: [_, denied]}}}} =
               AgentServer.await(owner_pending, 30_000)

      assert %{
               tool_name: "edit",
               tool_call_id: @tool_id,
               status: :error,
               error: %{"message" => message}
             } = denied

      assert message =~ "permission_denied"

      assert {:ok,
              %{
                reply: %{
                  data: %{status: :completed, session_entries: entries, tool_attempts: [read]}
                }
              }} =
               AgentServer.await(caller_pending, 30_000)

      assert %{
               tool_name: "read",
               tool_call_id: @tool_id,
               status: :ok,
               output: %{"content" => content}
             } = read

      assert content =~ @assertion

      owner_session = AgentServer.snapshot(workspace.agent).agent.state.session
      caller_session = Session.append(caller, Enum.map(entries, &decode_entry/1))
      refute owner_session.id == caller_session.id
      assert shared_exchange(owner_session, owner.id) == [{"edit", "error"}]
      assert shared_exchange(caller_session, inspect_only.id) == [{"read", "ok"}]
      assert :ok = Workspace.check_unchanged(workspace)
    after
      Workspace.close(workspace)
    end
  end

  defp wait_for_queued_review(agent, attempts) do
    case AgentServer.status(agent) do
      %{queue_depth: 1, work_state: :running} ->
        :ok

      _status when attempts > 0 ->
        Process.sleep(10)
        wait_for_queued_review(agent, attempts - 1)

      status ->
        {:error, status}
    end
  end

  defp shared_exchange(session, request) do
    assert {:ok, %{entries: entries}} = Projection.explain(session, %{})
    assert Enum.all?(entries, &(&1.refs[:request_id] == request))

    for %{message: %{role: :tool, tool_call_id: @tool_id, name: name, metadata: metadata}} <-
          entries do
      assert Enum.any?(entries, fn entry ->
               Enum.any?(entry.message.tool_calls, &match?(%{id: @tool_id, name: ^name}, &1))
             end)

      {name, to_string(metadata[:status] || metadata["status"])}
    end
  end

  defp decode_entry(encoded) do
    {:ok, entry} = Thread.Entry.decode(encoded)
    entry
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    @owner_request "Try to remove the protected assertion."
    @caller_request "Inspect the protected assertion."
    @tool_id "shared-review-call"
    @assertion "assert MapAccess.get_raw(%{flag: false}, :flag, :fallback) === false"

    def owner_request, do: @owner_request
    def caller_request, do: @caller_request

    defp reply(%{role: :user, content: [%{text: @owner_request}]}) do
      ref = make_ref()

      send(
        Process.whereis(Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatchVerification),
        {:owner_model_request, self(), ref}
      )

      receive do
        {:continue_owner_review, ^ref} ->
          {:tool, "owner-read", "read", %{path: PatchFixture.regression_path()}}
      after
        15_000 -> {:error, :caller_review_was_not_queued}
      end
    end

    defp reply(%{role: :user, content: [%{text: @caller_request}]}),
      do: {:tool, @tool_id, "read", %{path: PatchFixture.regression_path()}}

    defp reply(%{role: :tool, name: "read", tool_call_id: "owner-read", content: [%{text: text}]}) do
      %{"path" => path, "revision" => revision} = Jason.decode!(text)

      {:tool, @tool_id, "edit",
       %{path: path, revision: revision, old_text: @assertion, new_text: ":ok"}}
    end

    defp reply(%{role: :tool, name: name, tool_call_id: @tool_id}) when name in ["edit", "read"],
      do: {:text, "Reviewed the tool result."}
  end
end
