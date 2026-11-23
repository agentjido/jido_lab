defmodule Jido.Lab.GmailAttachmentIndex do
  use Jido.Lab.Scenario

  alias Jido.Connect
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.GmailAttachmentIndex.Fixture
  alias Jido.Realm

  @manifest "manifest.json"

  defmodule Agent do
    use Jido.Agent, name: "lab_gmail_attachment_index", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:mail, profile: :files)
    end

    routes do
      signal_source("/lab/gmail-attachment-index")

      route "lab.gmail_attachment_index.import", as: :import_page do
        action %{entries: entries},
          schema:
            Jido.Joi.object(%{
              entries:
                Jido.Joi.list(
                  Jido.Joi.object(%{
                    media: Jido.Joi.string(),
                    attachment_id: Jido.Joi.string() |> Jido.Joi.nullable(),
                    message_id: Jido.Joi.string()
                  })
                )
            }),
          context: context do
          Jido.Lab.GmailAttachmentIndex.import_page(context, entries)
        end

        state(:unchanged)
        reply("lab.gmail_attachment_index.imported", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "gmail-attachment-index",
      primary_agent: %{
        module: Jido.Lab.GmailAttachmentIndex.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Import Gmail attachment references into a replay-safe Local Realm manifest.",
      packages: ~w(jido jido_connect jido_connect_gmail jido_realm),
      fixture: "Two attachment pages, local Gmail client, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Import and replay the two attachment pages", &prove/1}]

  def exercise(opts \\ []) do
    root = Path.join(System.tmp_dir!(), "lab-gmail-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        :ok = File.write(Path.join(root, @manifest), "[]")

        Runtime.with_agent(Agent, &run(&1, root, opts),
          plugin_runtime_options: [{Realm.Plugin, bindings: %{mail: [root: root]}}]
        )
      after
        File.rm_rf(root)
      end
    end
  end

  def import_page(context, entries) do
    with {:ok, %{content: encoded}} <- Realm.file(context, :mail, :read, @manifest),
         {:ok, rows} <- Jason.decode(encoded),
         {:ok, updated} <- import_entries(context, entries, rows),
         {:ok, _} <- Realm.file(context, :mail, :edit, @manifest, Jason.encode!(updated)) do
      {:ok, %{rows: updated}}
    else
      {:error, reason} ->
        {:error, Jido.Error.execution_error("Attachment import failed", reason: reason)}
    end
  end

  defp import_entries(context, entries, initial) do
    entries
    |> Enum.filter(&(&1.media == "text/plain"))
    |> Enum.reduce_while({:ok, initial}, fn entry, {:ok, rows} ->
      case import_attachment(context, entry, rows) do
        {:ok, updated} -> {:cont, {:ok, updated}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp import_attachment(context, entry, rows) do
    if existing =
         Enum.find(
           rows,
           &(&1["message_id"] == entry.message_id and &1["attachment_id"] == entry.attachment_id)
         ) do
      with {:ok, %{content: bytes}} <- Realm.file(context, :mail, :read, existing["path"]),
           true <- digest(bytes) == existing["sha256"] do
        {:ok, rows}
      else
        false -> {:error, :changed_attachment}
        {:error, _} = error -> error
      end
    else
      fetch_and_save(context, entry, rows)
    end
  end

  defp fetch_and_save(context, entry, rows) do
    input = Map.take(entry, [:message_id, :attachment_id])
    path = digest(Jason.encode!([entry.message_id, entry.attachment_id])) <> ".txt"

    with {:ok, %{attachment: %{data: encoded}}} <-
           Connect.invoke(
             Connect.Gmail,
             "google.gmail.message.attachment.get",
             input,
             Fixture.credentials()
           ),
         {:ok, content} <- Base.url_decode64(encoded, padding: false),
         :ok <- save_file(context, path, content) do
      row = %{
        "message_id" => entry.message_id,
        "attachment_id" => entry.attachment_id,
        "path" => path,
        "sha256" => digest(content)
      }

      {:ok, rows ++ [row]}
    else
      :error -> {:error, :invalid_attachment_encoding}
      {:error, _} = error -> error
    end
  end

  defp save_file(context, path, content) do
    case Realm.file(context, :mail, :create, path, content) do
      {:ok, _} ->
        :ok

      {:error, :already_exists} ->
        case Realm.file(context, :mail, :read, path) do
          {:ok, %{content: ^content}} -> :ok
          {:ok, _} -> {:error, :changed_attachment}
          {:error, _} = error -> error
        end

      {:error, _} = error ->
        error
    end
  end

  defp run(agent, root, opts) do
    [first, second] = Fixture.pages()

    with {:ok, [_]} <- call(agent, first),
         {:ok, [row, _] = original} <- call(agent, second),
         :ok <- change_file_if_requested(root, row, opts),
         {:ok, ^original} <- call(agent, first),
         {:ok, ^original} <- call(agent, second),
         {:ok, files} <- File.ls(root),
         {:ok, ^original} <- root |> Path.join(@manifest) |> File.read!() |> Jason.decode() do
      contents =
        Map.new(original, &{&1["attachment_id"], File.read!(Path.join(root, &1["path"]))})

      {:ok, %{contents: contents, rows: original, files: Enum.sort(files)}}
    end
  end

  defp change_file_if_requested(root, row, opts) do
    if opts[:change_file], do: File.write(Path.join(root, row["path"]), "changed"), else: :ok
  end

  defp call(agent, page) do
    case Jido.AgentServer.call(agent, Agent.import_page_signal!(%{entries: page})) do
      {:ok, %{status: :committed, reply: %{data: %{rows: rows}}}} -> {:ok, rows}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the manifest rows and the number of stored text attachments after replay.",
             result,
             "Replay leaves two text attachments and two manifest rows."
           ) do
      ids = Enum.map_join(result.rows, ", ", & &1["attachment_id"])

      {:ok, state,
       [
         {"Attachment IDs", ids},
         {"Realm files including manifest", to_string(length(result.files))},
         {"Scripted model review", review}
       ]}
    end
  end
end
