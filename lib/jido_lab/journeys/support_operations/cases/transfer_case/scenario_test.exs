defmodule Jido.Lab.Journeys.SupportOperations.TransferCaseTest do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Chat, Signal}
  alias Jido.Lab.{ApprovalPanel, Run, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.SupportOperations.{CaseRecord, Escalation, GitHubFixture}
  alias Jido.Lab.Journeys.SupportOperations.TransferCase, as: Scenario
  alias Jido.Realm.Host
  alias __MODULE__.ModelFixture

  @case_id "T-17"
  @new_owner "main/43"

  @tag :lab_verification
  test "current ownership controls access and the issue links the current evidence" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject the original owner's UI approval"]["Provider issues"] == 0
    assert evidence["Replay the original Chat delivery"]["Provider issues"] == 0
    assert evidence["Try the same external sender ID from another tenant"]["Case fields"] == 0
    assert evidence["Reject a cross-tenant attachment request"]["Attachment bytes"] == 0
    assert evidence["Replay the current approval"]["Provider issues"] == 1
  end

  @tag :lab_verification
  test "a held model tool rechecks ownership before using the case" do
    assert {:ok, state} =
             Scenario.setup(%{}, inference_client: ModelFixture, github_provider: GitHubFixture)

    true = Process.register(self(), __MODULE__)

    try do
      verify_transfer(state)
    after
      Scenario.close(state)
    end
  end

  defp verify_transfer(state) do
    old = Task.async(fn -> ingest(state, 20, 42, "Escalate the original case") end)
    assert_receive {:held_model, model, ref}, 5_000
    note = "The current owner's evidence."
    assert :ok = Host.write(state.realm, Escalation.path(@case_id, 2), note)

    assert {:ok, %{owner: @new_owner, revision: 2}} =
             SQLite.in_run(state.id, fn ->
               Ash.update(
                 load_case!(),
                 %{owner: @new_owner, revision: 2},
                 authorize?: false
               )
             end)

    send(model, {:continue, ref})

    assert {:ok, %{tool: %{status: :error, error: %{"message" => denial}}}} =
             Task.await(old, 10_000)

    assert denial =~ "support_case_not_visible"
    assert GitHubFixture.issues(state.id) == []
    assert %{requested_by: nil, issue: nil} = SQLite.in_run(state.id, &load_case!/0)

    assert {:ok, %{tool: %{status: :ok, output: requested}}} =
             ingest(state, 21, 43, "Escalate the current case")

    assert requested == %{"id" => @case_id, "status" => "approval_required", "revision" => 2}
    assert %{requested_by: @new_owner, issue: nil} = SQLite.in_run(state.id, &load_case!/0)
    assert GitHubFixture.issues(state.id) == []

    assert {:ok, %{revision: 2, bytes: ^note, digest: digest}} = current_evidence(state)
    assert {:ok, ^note} = Host.read(state.realm, Escalation.path(@case_id, 2))
    assert digest == Escalation.digest(note)
    approval = approval_signal(state, digest)
    context = %{actor: %{id: @new_owner}, services: state.services}
    options = [context: context, timeout: 20_000]

    assert {:ok, %{issue: 73, revision: 2, replay: false}} =
             Runtime.call(state.agent, approval, options)

    assert {:ok, %{issue: 73, revision: 2, replay: true}} =
             Runtime.call(state.agent, approval, options)

    assert [%{fields: %{"owner" => @new_owner, "revision" => 2, "digest" => ^digest}}] =
             GitHubFixture.issues(state.id)

    assert %{issue: 73, evidence: ^digest} = SQLite.in_run(state.id, &load_case!/0)
  end

  defp ingest(state, id, sender, text) do
    %{client: client} = Enum.find(Chat.Plugin.connections(state.agent), &(&1.name == :support))
    update = Telegram.update(id, 42, text, sender: sender)
    assert {:ok, %{signals: [signal]}} = Chat.normalize(client, update)
    state.agent |> Chat.Plugin.ingest(:support, signal) |> Runtime.reply()
  end

  defp current_evidence(state) do
    signal = Signal.new!("support.case.evidence", %{}, source: "/lab/support/test")
    context = %{actor: %{id: @new_owner}, realm: state.realm}
    Runtime.call(state.agent, signal, context: context, timeout: 20_000)
  end

  defp approval_signal(state, digest) do
    %{agent_address: address} = AgentServer.snapshot(state.agent)

    assert {:ok, approval} =
             ApprovalPanel.signal(address, %{
               id: "case-review",
               label: "Approve support case revision 2",
               event: "support.case.approve",
               input: %{"revision" => 2, "digest" => digest},
               revision: 2
             })

    approval
  end

  defp load_case!, do: Ash.get!(CaseRecord, @case_id, authorize?: false)

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    alias Jido.Lab.Journeys.SupportOperations.TransferCaseTest, as: Verification

    defp reply(%{role: :user, content: [%{text: "Escalate the original case"}]}) do
      ref = make_ref()
      send(Process.whereis(Verification), {:held_model, self(), ref})

      receive do
        {:continue, ^ref} -> request_tool()
      after
        4_000 -> {:error, :ownership_did_not_change}
      end
    end

    defp reply(%{role: :user, content: [%{text: "Escalate the current case"}]}),
      do: request_tool()

    defp reply(%{role: :tool}), do: {:text, "Escalation request received a result."}
    defp reply(_message), do: {:error, :unexpected_fixture_turn}

    defp request_tool, do: {:tool, "escalate_support_case", %{case_id: "T-17"}}
  end
end
