defmodule Jido.Lab.Journeys.DocumentWork.ConcurrentReview do
  alias Jido.{AgentServer, Chat}
  alias Jido.Connect.Error.ProviderError
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.DocumentWork.{Agent, DocsFixture, Record, Review}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host
  alias __MODULE__.ModelFixture

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../review.ex", "../../record.ex", "../../docs_fixture.ex"],
    definition: %{
      id: "reconcile-reviewed-document",
      summary: "Rebase Chat feedback onto a concurrent provider edit and approve the new draft.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat jido_connect jido_realm ash_jido jidoka_ui),
      fixture: "A Telegram review and a Google Docs revision conflict",
      inference: :fixture,
      fields: [
        %{
          id: "write_reply",
          label: "First Docs write reply",
          default: "normal",
          choices: ["normal", "lost"]
        }
      ],
      trace: true
    }

  @stage "documents.review.stage"
  @approve "documents.review.approve"
  @comment "Record the release date."
  @original "Draft release\n"
  @changed "Published title\n"
  @initial_draft @original <> @comment <> "\n"
  @final_draft @changed <> @comment <> "\n"

  @impl true
  def setup(%{"write_reply" => reply}) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-docs-" <> id)

    with :ok <- File.mkdir(root),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      start(%{id: id, root: root, realm: realm, lose_reply?: reply == "lost"})
    else
      error ->
        File.rm_rf(root)
        error
    end
  end

  defp start(state) do
    with {:ok, _} <- Record.start(state.id, Path.join(state.root, "review.sqlite")),
         {:ok, _} <- DocsFixture.start(state.id, state.lose_reply?),
         {:ok, agent} <- Runtime.start_agent(Agent, id: state.id, state: %{run: state.id}) do
      docs = %{
        id: "release",
        options: DocsFixture.options(state.id),
        realm: state.realm,
        inference_client: ModelFixture
      }

      {:ok, Map.merge(state, %{agent: agent, docs: docs})}
    else
      error ->
        close(state)
        error
    end
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(DocsFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      {"Accept a review comment from Chat", &comment/1},
      {"Replay the review comment and reject changed content", &replay_comment/1},
      %Step{
        label: "Stage a draft against the first revision",
        signal: {@stage, %{}},
        call_options: &options/1,
        observe: &staged(&1, &2, "rev-1", @initial_draft, 1)
      },
      {"Change the provider title and hold the notice", &advance/1},
      %Step{
        label: "Submit approval for the old provider revision",
        signal: {@approve, & &1.approval},
        call_options: &options/1,
        observe: fn _, _ -> {:error, :old_revision_was_written} end,
        observe_error: &conflict/2
      },
      %Step{
        label: "Deliver the change notice and rebuild the draft",
        signal: {@stage, %{}},
        call_options: &options/1,
        observe: &staged(&1, &2, "rev-2", @final_draft, 2)
      },
      %Step{
        label: "Approve and write the reconciled draft",
        signal: {@approve, & &1.approval},
        call_options: &options/1,
        observe: &published/2,
        observe_error: &lost_reply/2
      },
      %Step{
        label: "Replay the provider change notice",
        signal: {@stage, %{}},
        call_options: &options/1,
        observe: &published/2
      }
    ]
  end

  defp options(state), do: [context: %{docs: state.docs}]

  defp comment(state) do
    with {:ok, %{message: message}} <- send_comment(state, @comment),
         {:ok, %{message: ^message, comment: @comment <> "\n"}} <- record(state) do
      {:ok, state, [{"Input signal", "jido.chat.message.received"}, {"Review message", message}]}
    end
  end

  defp replay_comment(state) do
    with {:ok, %{message: message}} <- send_comment(state, @comment),
         {:error, %{details: %{reason: :review_comment_payload_changed}}} <-
           send_comment(state, "Replace the approved release plan."),
         {:ok, %{message: ^message, comment: @comment <> "\n"}} <- record(state) do
      {:ok, state, [{"Identical replay accepted", true}, {"Changed replay refused", true}]}
    else
      result -> {:error, {:comment_replay_mismatch, result}}
    end
  end

  defp send_comment(state, text) do
    [%{client: client}] = Chat.Plugin.connections(state.agent)
    update = Telegram.update(42, 42, text)

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, update) do
      Chat.Plugin.ingest(state.agent, :documents, signal) |> Runtime.reply()
    end
  end

  defp staged(
         state,
         %{
           revision: rev,
           digest: digest,
           plan_id: plan,
           status: :waiting,
           model_request: request
         },
         rev,
         draft,
         version
       ) do
    %{agent_address: owner} = AgentServer.snapshot(state.agent)

    approval = %{
      id: "document-review",
      label: "Approve draft for #{rev}",
      event: @approve,
      revision: version,
      input: %{"revision" => rev, "digest" => digest, "plan_id" => plan}
    }

    with true <- is_binary(request),
         {:ok, ^draft} <- Host.read(state.realm, Review.draft_path()),
         ^digest <- Review.digest(draft),
         {:ok, %{base: ^rev, digest: ^digest, prepared: %{"id" => ^plan}}} <- record(state),
         {:error, %Jidoka.UI.Error{code: :unexpected_values, details: %{values: ["plan_id"]}}} <-
           ApprovalPanel.signal(owner, approval, %{"plan_id" => "browser-plan"}),
         {:ok, %{data: %{"input" => %{"plan_id" => ^plan}}} = signal} <-
           ApprovalPanel.signal(owner, approval) do
      {:ok, Map.put(state, :approval, signal),
       [
         {"Base revision", rev},
         {"Draft digest", digest},
         {"Prepared action ID", plan},
         {"Model request", request},
         {"Browser plan override", "Rejected"}
       ]}
    else
      result -> {:error, {:review_approval_boundary_failed, result}}
    end
  end

  defp advance(state) do
    with :ok <- DocsFixture.advance(state.id),
         %{document: %{text: @changed, revision_id: "rev-2"}, writes: []} <-
           DocsFixture.snapshot(state.id) do
      {:ok, state, [{"Provider revision", "rev-2"}, {"Notices delivered", 0}]}
    end
  end

  defp conflict(state, %ProviderError{reason: :revision_conflict, status: 409}) do
    with %{document: %{text: @changed}, writes: [%{accepted: false, revision: "rev-1"}]} <-
           DocsFixture.snapshot(state.id),
         {:ok, %{published: nil, base: "rev-1"}} <- record(state) do
      {:ok, state, [{"Rejected base revision", "rev-1"}, {"Successful writes", 0}]}
    end
  end

  defp conflict(_state, error), do: {:error, error}

  defp lost_reply(%{lose_reply?: true} = state, %ProviderError{
         reason: :write_reply_lost,
         status: 503
       }) do
    with {:ok, %{published: nil, approved_digest: digest, digest: digest}} <- record(state),
         %{document: %{text: @final_draft, revision_id: "rev-3"}} <-
           DocsFixture.snapshot(state.id) do
      {:ok, state, [{"Provider accepted the write", true}, {"Published receipt", "Pending"}]}
    else
      result -> {:error, {:write_recovery_mismatch, result}}
    end
  end

  defp lost_reply(_state, error), do: {:error, error}

  defp published(state, %{status: :published, revision: "rev-3", digest: digest}) do
    with {:ok, @final_draft} <- Host.read(state.realm, Review.draft_path()),
         ^digest <- Review.digest(@final_draft),
         {:ok, %{base: "rev-2", published: "rev-3", digest: ^digest}} <- record(state),
         %{
           document: %{text: @final_draft, revision_id: "rev-3"},
           writes: [%{accepted: true, revision: "rev-2"}, %{accepted: false, revision: "rev-1"}]
         } <- DocsFixture.snapshot(state.id) do
      {:ok, state,
       [{"Published revision", "rev-3"}, {"Draft digest", digest}, {"Successful writes", 1}]}
    end
  end

  defp record(state), do: SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user, content: [%{text: text}]}) do
      case Jason.decode(text) do
        {:ok, %{"document" => %{"revision_id" => revision}, "review" => append}} ->
          {:object, %{"base_revision" => revision, "append" => append}}

        _ ->
          {:error, :expected_document_and_review}
      end
    end

    defp reply(_message), do: {:error, :unexpected_model_request}
  end
end
