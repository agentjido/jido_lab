defmodule Jido.Lab.Journeys.DocumentWork.RecoverAttachment do
  alias Jido.Chat
  alias Jido.Lab.{Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.DocumentWork.{Agent, Attachment, AttachmentFixture, Import}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../attachment.ex",
      "../../import.ex",
      "../../attachment_fixture.ex"
    ],
    definition: %{
      id: "recover-chat-attachment",
      summary:
        "Restart after the Realm write and complete one Ash import from the original Chat delivery.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat jido_realm ash_jido),
      fixture: "Telegram text attachment, local Realm, and SQLite",
      fields: [],
      trace: true,
      inference: :fixture
    }

  @bytes "Review notes\nCheck approved quantities.\n"
  @stage "documents.attachment.stage"
  @complete "documents.attachment.complete"
  @review "documents.attachment.review"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-attachment-" <> id)

    state = %{
      id: id,
      root: root,
      files: Path.join(root, "files"),
      database: Path.join(root, "files.sqlite")
    }

    with :ok <- File.mkdir(root),
         :ok <- File.mkdir(state.files),
         {:ok, realm} <- open_realm(state) do
      start(Map.put(state, :realm, realm))
    else
      error ->
        File.rm_rf(root)
        error
    end
  end

  defp start(state) do
    with {:ok, _} <- open_db(state),
         {:ok, _} <- AttachmentFixture.start(state.id),
         {:ok, agent} <- start_agent(state),
         {:ok, signal} <- normalize(agent) do
      {:ok, Map.merge(state, %{agent: agent, signal: signal})}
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

    if journal = GenServer.whereis(AttachmentFixture.name(state.id)),
      do: Elixir.Agent.stop(journal)

    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      {"Admit the Telegram attachment", &admit(&1, false, false)},
      %Step{
        label: "Write the verified attachment to Realm",
        signal: {@stage, &payload/1},
        call_options: &options/1,
        observe: &staged/2
      },
      {"Restart after the file write and before completion", &restart/1},
      {"Replay the original attachment delivery", &admit(&1, true, false)},
      %Step{
        label: "Reject a model review of an incomplete import",
        signal: {@review, &review_payload/1},
        call_options: &options/1,
        observe: fn _, _ -> {:error, :incomplete_attachment_reviewed} end,
        observe_error: &review_denied(&1, &2, :attachment_not_completed)
      },
      %Step{
        label: "Complete the import from the saved file",
        signal: {@complete, &payload/1},
        call_options: &options/1,
        observe: &completed(&1, &2, false)
      },
      {"Replay the completed attachment delivery", &admit(&1, true, true)},
      %Step{
        label: "Replay completion with the same receipt",
        signal: {@complete, &payload/1},
        call_options: &options/1,
        observe: &completed(&1, &2, true)
      },
      {"Change the saved attachment bytes", &tamper/1},
      %Step{
        label: "Reject a model review of changed bytes",
        signal: {@review, &review_payload/1},
        call_options: &options/1,
        observe: fn _, _ -> {:error, :changed_attachment_reviewed} end,
        observe_error: &review_denied(&1, &2, :attachment_digest_mismatch)
      },
      %Step{
        label: "Review only the completed, verified attachment",
        signal: {@review, &review_payload/1},
        call_options: &options/1,
        observe: &reviewed(&1, &2, false)
      },
      %Step{
        label: "Replay the model review receipt",
        signal: {@review, &review_payload/1},
        call_options: &options/1,
        observe: &reviewed(&1, &2, true)
      }
    ]
  end

  defp admit(state, replay, completed) do
    with {:ok, %{id: id, replay: ^replay, completed: ^completed}} <-
           Chat.Plugin.ingest(state.agent, :documents, state.signal) |> Runtime.reply(),
         {:ok, [%{id: ^id, completed: ^completed}]} <- records(state) do
      {:ok, Map.put(state, :import, id),
       [
         {"Input signal", state.signal.type},
         {"Import", id},
         {"Replay", replay},
         {"Completed", completed}
       ]}
    end
  end

  defp staged(state, %{id: id, digest: digest, completed: false}) do
    with ^digest <- Attachment.digest(@bytes),
         :ok <- check_file(state, id),
         {:ok, [%{id: ^id, digest: ^digest, completed: false}]} <- records(state),
         [:lookup, :download] <- AttachmentFixture.calls(state.id) do
      {:ok, Map.put(state, :digest, digest),
       [{"Original digest", digest}, {"Files", 1}, {"Completed imports", 0}]}
    end
  end

  defp restart(state) do
    id = state.import
    digest = state.digest

    with :ok <- Runtime.stop_agent(state.agent),
         false <- Process.alive?(state.agent),
         :ok <- Host.close(state.realm),
         :ok <- Supervisor.stop(GenServer.whereis(SQLite.name(state.id))),
         {:ok, _} <- open_db(state),
         {:ok, realm} <- open_realm(state),
         {:ok, agent} <- start_agent(state),
         {:ok, [%{id: ^id, digest: ^digest, completed: false}]} <- records(state),
         :ok <- check_file(%{state | realm: realm}, id) do
      {:ok, %{state | agent: agent, realm: realm},
       [{"Recovered import", id}, {"Original digest", digest}]}
    end
  end

  defp completed(state, %{id: id, digest: digest, completed: true, replay: replay}, replay) do
    with true <- id == state.import and digest == state.digest,
         {:ok, [%{id: ^id, digest: ^digest, completed: true}]} <- records(state),
         :ok <- check_file(state, id),
         [:lookup, :download] <- AttachmentFixture.calls(state.id) do
      {:ok, state,
       [
         {"Import", id},
         {"Original digest", digest},
         {"Completed imports", 1},
         {"Files", 1},
         {"Downloads", 1}
       ]}
    end
  end

  defp tamper(state) do
    with :ok <- Host.write(state.realm, Attachment.path(state.import), "Changed attachment\n") do
      {:ok, state, [{"Attachment matches digest", false}]}
    end
  end

  defp review_denied(state, %{details: %{reason: reason}}, reason) do
    with {:ok, [%{model_request: nil}]} <- records(state),
         [:lookup, :download] <- AttachmentFixture.calls(state.id),
         :ok <- restore_if_changed(state, reason) do
      {:ok, state, [{"Model receipts", 0}]}
    end
  end

  defp restore_if_changed(state, :attachment_digest_mismatch),
    do: Host.write(state.realm, Attachment.path(state.import), @bytes)

  defp restore_if_changed(_state, :attachment_not_completed), do: :ok

  defp reviewed(state, %{id: id, digest: digest, model_request: request, replay: replay}, replay) do
    with true <- id == state.import and digest == state.digest and is_binary(request),
         true <- state[:model_request] in [nil, request],
         {:ok, [%{id: ^id, digest: ^digest, completed: true, model_request: ^request}]} <-
           records(state),
         :ok <- check_file(state, id),
         [:lookup, :download] <- AttachmentFixture.calls(state.id) do
      {:ok, Map.put(state, :model_request, request),
       [{"Model receipt", request}, {"Reviewed digest", digest}, {"Model receipts", 1}]}
    end
  end

  defp check_file(state, id) do
    path = Attachment.path(id)

    with {:ok, @bytes} <- Host.read(state.realm, path),
         {:ok, [file]} when file == binary_part(path, 1, byte_size(path) - 1) <-
           File.ls(state.files) do
      :ok
    else
      error -> {:error, {:attachment_file_mismatch, error}}
    end
  end

  defp normalize(agent) do
    update =
      Telegram.update(17, 42, "Review notes")
      |> put_in(["message", "document"], %{
        "file_id" => "notes-1",
        "file_name" => "notes.txt",
        "mime_type" => "text/plain"
      })

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client(agent), update),
         do: {:ok, signal}
  end

  defp options(state) do
    intake = %{
      client: client(state.agent),
      realm: state.realm,
      options: [fixture: state.id, bytes: @bytes]
    }

    [context: %{intake: intake, jido_ai_inference_client: __MODULE__.ReviewFixture}]
  end

  defp payload(state), do: %{id: state.import}
  defp review_payload(state), do: %{id: state.import, digest: state.digest}
  defp records(state), do: SQLite.in_run(state.id, fn -> Ash.read(Import) end)
  defp open_db(state), do: Import.start(state.id, state.database)

  defp open_realm(state),
    do:
      Host.open(
        id: state.id,
        adapter: Jido.VFS.Adapter.Local,
        adapter_opts: [prefix: state.files]
      )

  defp start_agent(state), do: Runtime.start_agent(Agent, id: state.id, state: %{run: state.id})

  defp client(agent),
    do: Enum.find(Chat.Plugin.connections(agent), &(&1.name == :documents)).client

  defmodule ReviewFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{content: [%{text: input}]}) do
      %{"attachment" => attachment, "digest" => digest, "text" => text} = Jason.decode!(input)
      true = is_binary(attachment) and digest == Attachment.digest(text)
      {:object, %{"digest" => digest}}
    end
  end
end
