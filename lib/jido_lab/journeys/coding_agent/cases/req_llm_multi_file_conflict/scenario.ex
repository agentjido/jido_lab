defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMMultiFileConflict do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../patch_set.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-multi-file-conflict",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.patch.apply_set"},
      summary: "Rename an option, restore a partial write, and preserve a concurrent edit.",
      packages: ~w(jido jido_realm),
      fixture: "ReqLLM option definition and caller in a memory Realm"
    }

  @definition "lib/req_llm/options.ex"
  @caller "lib/req_llm.ex"
  @option_definition "defmodule ReqLLM.Options do\n  def default, do: [fallback: :none]\nend\n"
  @option_call "defmodule ReqLLM do\n  def options, do: Keyword.put(ReqLLM.Options.default(), :fallback, :error)\nend\n"

  @impl true
  def setup(_inputs, opts \\ []) do
    files = %{@definition => @option_definition, @caller => @option_call}
    Workspace.start(Keyword.put(opts, :files, files))
  end

  @impl true
  def steps do
    apply_set = {"coding.patch.apply_set", &patch/1}

    [
      read_step("Read the option definition", @definition, &observe_file/2),
      %Step{
        label: "Reject a malformed patch before editing",
        signal: {"coding.patch.apply_set", &malformed_patch/1},
        observe: fn _, reply -> {:error, {:malformed_patch_was_processed, reply}} end,
        observe_error: &malformed_rejected/2
      },
      read_step("Read the caller before the host edit", @caller, &advance_caller/2),
      %Step{label: "Restore the partial rename", signal: apply_set, observe: &verify_rollback/2},
      read_step("Read the restored definition", @definition, &observe_file/2),
      read_step("Read the current caller", @caller, &observe_file/2),
      %Step{label: "Apply the rename to both files", signal: apply_set, observe: &verify_rename/2}
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp read_step(label, path, observer) do
    %Step{
      label: label,
      signal: {"realm.file.read_revision", %{realm: :work, path: path}},
      observe: &observer.(&1, {path, &2})
    }
  end

  defp observe_file(workspace, {path, reply}) do
    case Workspace.read(workspace, path) do
      {:ok, ^reply} ->
        files = Map.put(Map.get(workspace, :read, %{}), path, reply)

        {:ok, Map.put(workspace, :read, files),
         [{"File", path}, {"Read revision", reply.revision}]}

      _ ->
        {:error, {:unexpected_file, path}}
    end
  end

  defp advance_caller(workspace, {@caller, reply} = observation) do
    changed = String.replace(reply.content, ":error", ":skip", global: false)

    with {:ok, workspace, evidence} <- observe_file(workspace, observation),
         {:ok, _} <- Workspace.write(workspace, @caller, changed),
         {:ok, %{content: ^changed} = host} <- Workspace.read(workspace, @caller),
         true <- host.revision != reply.revision do
      {:ok, Map.put(workspace, :host_edit, host), [{"Host revision", host.revision} | evidence]}
    else
      _ -> {:error, :could_not_change_caller}
    end
  end

  defp patch(workspace) do
    edits =
      for path <- [@definition, @caller] do
        file = workspace.read[path]
        %{path: path, revision: file.revision, content: rename(file.content)}
      end

    %{edits: edits}
  end

  defp malformed_patch(workspace) do
    file = workspace.read[@definition]
    edit = %{path: @definition, revision: file.revision, content: rename(file.content)}
    %{edits: [edit, %{edit | path: "lib/./req_llm/options.ex"}]}
  end

  defp malformed_rejected(workspace, %{details: %{reason: :invalid_patch_path}}) do
    with :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace, [{"Malformed patch", "Rejected before edits"}]}
    end
  end

  defp malformed_rejected(_workspace, reason), do: {:error, reason}

  defp verify_rollback(workspace, reply) do
    expected = Map.put(workspace.before, @caller, workspace.host_edit)

    with %{
           status: :rolled_back,
           path: @caller,
           reason: ":conflict",
           restored: [@definition],
           unresolved: []
         } <- reply,
         {:ok, ^expected} <- Workspace.observe(workspace) do
      {:ok, workspace,
       [{"Conflict", @caller}, {"Restored file", @definition}, {"Host edit", "Preserved"}]}
    else
      _ -> {:error, {:unexpected_rollback, reply}}
    end
  end

  defp verify_rename(workspace, reply) do
    definition = String.replace(@option_definition, "fallback:", "on_missing:")
    caller = String.replace(@option_call, ":fallback, :error", ":on_missing, :skip")

    with %{status: :applied, paths: [@definition, @caller]} <- reply,
         {:ok,
          %{@definition => %{content: ^definition}, @caller => %{content: ^caller}} = after_edit} <-
           Workspace.observe(workspace),
         true <-
           Map.drop(after_edit, [@definition, @caller]) ==
             Map.drop(workspace.before, [@definition, @caller]) do
      {:ok, workspace,
       [{"Renamed option", "on_missing"}, {"Files changed", 2}, {"Other files", "Unchanged"}]}
    else
      _ -> {:error, {:unexpected_rename, reply}}
    end
  end

  defp rename(source), do: String.replace(source, "fallback", "on_missing")
end
