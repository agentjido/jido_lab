defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEdit do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../workspace.ex",
      "../../patch_fixture.ex",
      "../../fixtures/map_access.ex.txt"
    ],
    definition: %{
      id: "req-llm-preserve-concurrent-edit",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "realm(:work"},
      summary:
        "Reject a stale edit, then read again and apply the fix without losing the other edit.",
      packages: ~w(jido jido_realm),
      fixture: "Two writers in the same memory Realm"
    }

  @impl true
  def setup(_inputs), do: Workspace.start()

  @impl true
  def steps do
    read = {"realm.file.read_revision", %{realm: :work, path: Workspace.target()}}
    edit = {"realm.file.edit_revision", &edit_input/1}

    [
      %Step{
        label: "Read before the second writer",
        signal: read,
        observe: &make_competing_edit/2
      },
      %Step{
        label: "Reject the stale edit",
        signal: edit,
        observe: fn _workspace, _reply -> {:error, :stale_edit_succeeded} end,
        observe_error: &check_conflict/2
      },
      %Step{label: "Read the current revision", signal: read, observe: &check_fresh_read/2},
      %Step{label: "Retry and verify both edits", signal: edit, observe: &check_retry/2}
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp make_competing_edit(workspace, %{content: source, revision: revision} = file) do
    path = Workspace.target()

    changed =
      String.replace(source, "@moduledoc false", "@moduledoc \"Lookup helpers\"", global: false)

    with true <- file == workspace.before[path],
         {:ok, _} <- Workspace.write(workspace, path, changed),
         {:ok, competing} <- Workspace.read(workspace, path),
         true <- competing.content == changed and competing.revision != revision do
      {:ok, Map.merge(workspace, %{base: file, competing: competing}),
       [{"Read revision", revision}, {"Competing revision", competing.revision}]}
    else
      false -> {:error, :unexpected_competing_edit}
      {:error, _} = error -> error
    end
  end

  defp edit_input(workspace) do
    %{
      realm: :work,
      path: Workspace.target(),
      revision: workspace.base.revision,
      content: PatchFixture.apply_fix(workspace.base.content)
    }
  end

  defp check_conflict(workspace, %Jido.Error.ExecutionError{
         details: %{code: :realm_file_error, operation: :edit_revision, reason: :conflict}
       }),
       do: check_preserved(workspace)

  defp check_conflict(_workspace, reason), do: {:error, {:unexpected_conflict, reason}}

  defp check_preserved(workspace) do
    case Workspace.read(workspace, Workspace.target()) do
      {:ok, current} when current == workspace.competing ->
        {:ok, workspace, [{"Write result", "Stale revision"}, {"Competing edit", "Preserved"}]}

      {:ok, _other} ->
        {:error, :competing_edit_lost}

      {:error, _} = error ->
        error
    end
  end

  defp check_fresh_read(workspace, file) when file == workspace.competing do
    {:ok, %{workspace | base: file}, [{"Current revision", file.revision}]}
  end

  defp check_fresh_read(_workspace, _file), do: {:error, :unexpected_fresh_read}

  defp check_retry(workspace, _reply) do
    path = Workspace.target()
    expected = PatchFixture.apply_fix(workspace.competing.content)

    with {:ok, files} <- Workspace.observe(workspace),
         %{content: ^expected, revision: revision} <- files[path],
         true <- revision != workspace.competing.revision,
         true <- Map.delete(files, path) == Map.delete(workspace.before, path) do
      {:ok, workspace,
       [
         {"Final revision", revision},
         {"Competing edit", "Preserved"},
         {"Requested fix", "Applied"}
       ]}
    else
      {:error, _} = error -> error
      _ -> {:error, :patch_did_not_preserve_both_edits}
    end
  end
end
