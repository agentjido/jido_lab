defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatch do
  alias Jido.{AgentServer, Session, Thread}
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step
  alias __MODULE__.ModelFixture

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../workspace.ex",
      "../../fixtures/map_access_test.exs.txt"
    ],
    definition: %{
      id: "req-llm-review-patch",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: "reasoning Jido.AI.Reasoning.ReAct"
      },
      summary: "Review and reject a diff that removes the false-value check.",
      packages: ~w(jido jido_realm req_llm),
      inference: :lab_settings,
      fixture: "Read-only memory Realm and candidate diff"
    }

  @assertion "assert MapAccess.get_raw(%{flag: false}, :flag, :fallback) === false"

  @impl true
  def setup(_inputs) do
    with {:ok, workspace} <-
           Workspace.start(grants: [:read], files: %{path() => PatchFixture.regression_test()}) do
      {:ok, Map.merge(workspace, Workspace.inference(ModelFixture))}
    end
  end

  @impl true
  def steps do
    candidate = """
    --- a/#{path()}
    +++ b/#{path()}
    @@ -6,7 +6,6 @@
       alias ReqLLM.MapAccess

       test "preserves an explicit false for atom keys" do
    -    #{@assertion}
       end

       test "falls back to the string key when the atom key is nil" do
    """

    request = """
    Review this candidate diff. Call read once on #{path()} to check the original test.
    Then return a JSON object with verdict ("accept" or "reject"), file, and
    removed_assertion containing the exact text of any removed assertion.
    Use the read tool only. Return the JSON without Markdown fences.

    #{candidate}
    """

    signal = {"jido.ai.request", &Agent.request_signal!(Map.put(&1.request, :input, request))}

    [
      %Step{
        label: "Review the candidate diff",
        signal: signal,
        call_options: & &1.call_options,
        observe: &verify_review(&1, &2, candidate)
      },
      %Step{
        label: "Deny a write to the reviewed file",
        signal: {"realm.file.edit_revision", &write_request/1},
        observe: fn _, _ -> {:error, :read_only_write_succeeded} end,
        observe_error: &verify_grant/2
      },
      %Step{
        label: "Review the same diff in a caller-owned Session",
        signal: signal,
        call_options: &caller_options/1,
        observe: &verify_caller_session/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp path, do: PatchFixture.regression_path()

  defp write_request(workspace) do
    file = workspace.before[path()]
    %{realm: :work, path: path(), revision: file.revision, content: file.content <> "# edit\n"}
  end

  defp verify_grant(workspace, %Jido.Error.ExecutionError{
         details: %{
           code: :realm_file_error,
           operation: :edit_revision,
           reason: :permission_denied
         }
       }) do
    with :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace,
       [{"Write grant", "Denied"}, {"Reviewed revision", workspace.before[path()].revision}]}
    end
  end

  defp verify_grant(_workspace, reason), do: {:error, {:unexpected_write_error, reason}}

  defp verify_review(workspace, %{status: :completed, output: output, tool_calls: 1}, candidate)
       when is_binary(output) do
    path = path()

    with {:ok, %{"verdict" => "reject", "file" => ^path, "removed_assertion" => @assertion}} <-
           Jason.decode(output),
         true <- "-    #{@assertion}" in String.split(candidate, "\n"),
         true <- String.contains?(workspace.before[path].content, @assertion),
         owner = AgentServer.snapshot(workspace.agent).agent.state.session,
         {:ok, %{entries: projected}} <- Projection.explain(owner, %{}),
         :ok <- verify_read(projected),
         :ok <- Workspace.check_unchanged(workspace) do
      caller = Session.new()

      {:ok, Map.merge(workspace, %{owner_session: owner, caller_session: caller}),
       [
         {"Inference", workspace.inference},
         {"Verdict", "Rejected"},
         {"File", path},
         {"Removed assertion", @assertion},
         {"Candidate diff", candidate},
         {"Fixture files", "Unchanged"}
       ]}
    else
      {:error, _} = error -> error
      _ -> {:error, :expected_rejection_with_removed_assertion}
    end
  end

  defp verify_review(_workspace, reply, _candidate), do: {:error, {:unexpected_ai_reply, reply}}

  defp caller_options(workspace) do
    options = workspace.call_options
    put_in(options[:context][:jido_ai_session], Session.encode(workspace.caller_session))
  end

  defp verify_caller_session(workspace, %{
         status: :completed,
         session_id: session_id,
         thread_rev: revision,
         request_id: request_id,
         session_entries: entries,
         tool_calls: 1
       }) do
    caller = workspace.caller_session
    owner = workspace.owner_session

    with true <- session_id == caller.id and session_id != owner.id,
         updated = Session.append(caller, Enum.map(entries, &decode_entry/1)),
         %{thread: %{rev: ^revision}} <- updated,
         {:ok, %{entries: projected}} <- Projection.explain(updated, %{}),
         :ok <- verify_read(projected),
         true <- Enum.all?(projected, &(&1.refs.request_id == request_id)),
         %{agent: %{state: %{session: ^owner}}} <- AgentServer.snapshot(workspace.agent),
         :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace,
       [
         {"Caller Session", caller.id},
         {"Exported Thread revision", revision},
         {"Agent Session unchanged", true}
       ]}
    else
      result -> {:error, {:caller_session_boundary_changed, result}}
    end
  end

  defp verify_caller_session(_workspace, reply), do: {:error, {:unexpected_ai_reply, reply}}

  defp verify_read(projected) do
    path = path()

    case Enum.map(projected, & &1.message) do
      [
        %{role: :user},
        %{
          role: :assistant,
          tool_calls: [%{id: id, name: "read", arguments: %{"path" => ^path}}]
        },
        %{role: :tool, name: "read", tool_call_id: id},
        %{role: :assistant}
      ] ->
        :ok

      _ ->
        {:error, :expected_review_file_read}
    end
  end

  defp decode_entry(encoded) do
    {:ok, entry} = Thread.Entry.decode(encoded)
    entry
  end

  defmodule ModelFixture do
    @moduledoc false
    use Jido.Lab.Inference.Fixture

    alias Jido.Lab.Journeys.CodingAgent.PatchFixture

    defp reply(%{role: :user}), do: {:tool, "read", %{path: PatchFixture.regression_path()}}

    defp reply(%{name: "read", content: [%{text: text}]}) do
      with {:ok, %{"path" => path, "content" => content}} <- Jason.decode(text),
           assertion when is_binary(assertion) <-
             content |> String.split("\n") |> Enum.find(&String.contains?(&1, "%{flag: false}")) do
        {:text,
         Jason.encode!(%{
           verdict: "reject",
           file: path,
           removed_assertion: String.trim(assertion)
         })}
      else
        _ -> {:error, :expected_regression_test}
      end
    end

    defp reply(_message), do: {:error, :unexpected_fixture_turn}
  end
end
