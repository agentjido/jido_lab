defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMResumeApproval do
  alias Jido.{AgentServer, Persistence}
  alias Jido.Lab.Runtime
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../patch_approval.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-resume-approval",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.patch.approve"},
      summary: "Restore the same pending patch after restart and apply its approval once.",
      packages: ~w(jido jido_realm),
      fixture: "Temporary Jido file checkpoint and a memory Realm that survives the agent restart"
    }

  @namespace "jido-lab-coding-approval"

  @impl true
  def setup(_inputs) do
    root = Path.join(System.tmp_dir!(), "jido-lab-approval-" <> Jido.Id.uuid7())

    with {:ok, workspace} <- Workspace.start() do
      {:ok, Map.merge(workspace, %{checkpoint_root: root, store: {Persistence.File, path: root}})}
    end
  end

  @impl true
  def steps do
    approve = {"coding.patch.approve", &Map.take(&1.proposal, [:patch_id, :revision])}

    [
      %Step{
        label: "Read the base revision",
        signal: {"realm.file.read_revision", %{realm: :work, path: Workspace.target()}},
        observe: &observe_base/2
      },
      %Step{
        label: "Save the pending proposal and restart",
        signal: {"coding.patch.propose", &proposal/1},
        observe: &restart_with_pending_patch/2
      },
      %Step{label: "Approve the restored proposal", signal: approve, observe: &verify_applied/2},
      {"Try to save from the previous checkpoint", &verify_stale_checkpoint/1},
      %Step{label: "Replay the decision", signal: approve, observe: &verify_replay/2}
    ]
  end

  @impl true
  def close(workspace) do
    try do
      Workspace.close(workspace)
    after
      File.rm_rf(workspace.checkpoint_root)
    end
  end

  defp observe_base(workspace, reply) do
    with {:ok, ^reply} <- Workspace.read(workspace, Workspace.target()) do
      {:ok, Map.put(workspace, :base, reply), [{"Base revision", reply.revision}]}
    else
      result -> {:error, {:base_revision_mismatch, result}}
    end
  end

  defp proposal(%{base: base}) do
    %{
      path: Workspace.target(),
      revision: base.revision,
      content: PatchFixture.apply_fix(base.content)
    }
  end

  defp restart_with_pending_patch(
         workspace,
         %{status: :pending, patch_id: id, revision: revision} = reply
       ) do
    with true <- revision == workspace.base.revision,
         :ok <- Workspace.check_unchanged(workspace),
         %{agent: agent} <- AgentServer.snapshot(workspace.agent),
         :ok <- save(workspace, agent, 1, 0),
         :ok <- Runtime.stop_agent(workspace.agent),
         false <- Process.alive?(workspace.agent),
         {:ok, %{state: %{patches: %{^id => %{status: :pending, revision: ^revision}}}} = saved,
          saved_revision} <-
           load(workspace, agent.id),
         {:ok, restarted} <- Workspace.start_agent(workspace, saved) do
      {:ok,
       Map.merge(workspace, %{
         agent: restarted,
         agent_id: agent.id,
         proposal: reply,
         checkpoint: {saved, saved_revision}
       }),
       [
         {"Restored agent", agent.id},
         {"Restored patch", id},
         {"Checkpoint revision", saved_revision}
       ]}
    else
      result -> {:error, {:restore_pending_approval, result}}
    end
  end

  defp restart_with_pending_patch(_workspace, reply),
    do: {:error, {:expected_pending_approval, reply}}

  defp verify_applied(%{proposal: %{patch_id: id}, agent_id: agent_id} = workspace, reply) do
    expected = proposal(workspace).content
    {_saved, expected_revision} = workspace.checkpoint
    committed_revision = expected_revision + 1

    with %{status: :applied, patch_id: ^id, revision: revision} <- reply,
         true <- revision != workspace.base.revision,
         {:ok, %{content: ^expected, revision: ^revision} = file} <-
           Workspace.read(workspace, Workspace.target()),
         %{agent: %{id: ^agent_id} = agent} <- AgentServer.snapshot(workspace.agent),
         :ok <- save(workspace, agent, committed_revision, expected_revision) do
      {:ok, Map.put(workspace, :applied, file),
       [
         {"Approved patch", id},
         {"Applied revision", revision},
         {"Decision checkpoint", committed_revision}
       ]}
    else
      result -> {:error, {:expected_restored_approval_to_apply, result}}
    end
  end

  defp verify_stale_checkpoint(
         %{checkpoint: {saved, observed}, proposal: %{patch_id: id}} = workspace
       ) do
    revision = workspace.applied.revision
    committed = observed + 1
    attempted = committed + 1

    with {:error, :conflict} <- save(workspace, saved, attempted, observed),
         {:ok, %{state: %{patches: %{^id => %{status: :applied, applied_revision: ^revision}}}},
          ^committed} <- load(workspace, saved.id) do
      {:ok, workspace,
       [
         {"Stale writer revision", observed},
         {"Rejected proposed checkpoint", attempted},
         {"Retained checkpoint", committed}
       ]}
    else
      result -> {:error, {:expected_checkpoint_conflict, result}}
    end
  end

  defp verify_replay(
         %{proposal: %{patch_id: id}, applied: %{revision: revision} = file} = workspace,
         reply
       ) do
    with %{status: :already_applied, patch_id: ^id, revision: ^revision} <- reply,
         {:ok, ^file} <- Workspace.read(workspace, Workspace.target()),
         {:ok, %{state: %{patches: patches}}, 2} <- load(workspace, workspace.agent_id),
         [{^id, %{status: :applied, applied_revision: ^revision}}] <- Map.to_list(patches) do
      {:ok, workspace,
       [{"Duplicate approval", "Ignored"}, {"Stored decisions", 1}, {"Final revision", revision}]}
    else
      result -> {:error, {:expected_one_stored_decision, result}}
    end
  end

  defp save(workspace, agent, revision, expected_revision) do
    Persistence.save_agent(workspace.store, agent,
      namespace: @namespace,
      revision: revision,
      expected_revision: expected_revision
    )
  end

  defp load(workspace, id),
    do: Persistence.load_agent_with_revision(workspace.store, Agent, id, namespace: @namespace)
end
