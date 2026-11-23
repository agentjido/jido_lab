defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMExactRevisionApproval do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../patch_approval.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-exact-revision-approval",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.patch.approve"},
      summary: "Bind approval to a proposed revision, then reject stale and duplicate writes.",
      packages: ~w(jido jido_realm),
      fixture: "One source file and two writers in a memory Realm"
    }

  @impl true
  def setup(_inputs), do: Workspace.start()

  @impl true
  def steps do
    read = {"realm.file.read_revision", %{realm: :work, path: Workspace.target()}}
    propose = {"coding.patch.propose", &proposal/1}
    approve = {"coding.patch.approve", &approval/1}

    [
      %Step{label: "Read the proposed base", signal: read, observe: &observe_read/2},
      %Step{label: "Propose a fix before a host edit", signal: propose, observe: &advance_base/2},
      %Step{
        label: "Reject approval of the old revision",
        signal: approve,
        observe: &verify_stale/2
      },
      %Step{label: "Read the current revision", signal: read, observe: &observe_read/2},
      %Step{label: "Propose the fix again", signal: propose, observe: &observe_proposal/2},
      %Step{label: "Approve the current revision", signal: approve, observe: &verify_applied/2},
      %Step{label: "Replay the same approval", signal: approve, observe: &verify_replay/2}
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp proposal(%{source: source}) do
    %{
      path: Workspace.target(),
      revision: source.revision,
      content: PatchFixture.apply_fix(source.content)
    }
  end

  defp approval(%{proposal: proposal}), do: Map.take(proposal, [:patch_id, :revision])

  defp observe_read(workspace, reply) do
    with {:ok, ^reply} <- Workspace.read(workspace, Workspace.target()) do
      {:ok, Map.put(workspace, :source, reply), [{"Read revision", reply.revision}]}
    else
      _ -> {:error, :read_revision_mismatch}
    end
  end

  defp observe_proposal(
         %{source: source} = workspace,
         %{status: :pending, revision: revision} = reply
       )
       when revision == source.revision do
    with {:ok, ^source} <- Workspace.read(workspace, Workspace.target()) do
      {:ok, Map.put(workspace, :proposal, reply), [{"Proposed patch", reply.patch_id}]}
    else
      _ -> {:error, :proposal_edited_source}
    end
  end

  defp observe_proposal(_workspace, reply), do: {:error, {:unexpected_proposal, reply}}

  defp advance_base(workspace, reply) do
    path = Workspace.target()
    changed = workspace.source.content <> "\n# Host edit\n"

    with {:ok, workspace, evidence} <- observe_proposal(workspace, reply),
         {:ok, _} <- Workspace.write(workspace, path, changed),
         {:ok, %{content: ^changed} = file} <- Workspace.read(workspace, path),
         true <- file.revision != workspace.source.revision do
      {:ok, Map.put(workspace, :competing, file), [{"Host revision", file.revision} | evidence]}
    else
      _ -> {:error, :could_not_advance_revision}
    end
  end

  defp verify_stale(%{proposal: %{patch_id: id}, competing: file} = workspace, reply) do
    with %{status: :stale, patch_id: ^id} <- reply,
         {:ok, ^file} <- Workspace.read(workspace, Workspace.target()) do
      {:ok, workspace, [{"Old approval", "Rejected"}, {"Host edit", "Preserved"}]}
    else
      _ -> {:error, {:unexpected_stale_approval, reply}}
    end
  end

  defp verify_applied(%{proposal: %{patch_id: id}, source: source} = workspace, reply) do
    path = Workspace.target()
    expected = PatchFixture.apply_fix(source.content)

    with %{status: :applied, patch_id: ^id, revision: revision} <- reply,
         {:ok, %{^path => %{content: ^expected, revision: ^revision} = file} = files} <-
           Workspace.observe(workspace),
         true <- revision != source.revision,
         true <- Map.delete(files, path) == Map.delete(workspace.before, path) do
      {:ok, Map.put(workspace, :applied, file), [{"Approved revision", revision}]}
    else
      _ -> {:error, {:unexpected_applied_approval, reply}}
    end
  end

  defp verify_replay(
         %{proposal: %{patch_id: id}, applied: %{revision: revision} = file} = workspace,
         reply
       ) do
    with %{status: :already_applied, patch_id: ^id, revision: ^revision} <- reply,
         {:ok, ^file} <- Workspace.read(workspace, Workspace.target()) do
      {:ok, workspace, [{"Duplicate approval", "Ignored"}, {"Final revision", revision}]}
    else
      _ -> {:error, {:unexpected_duplicate_approval, reply}}
    end
  end
end
