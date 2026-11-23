defmodule Jido.Lab.GmailAttachmentIndex do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../gmail_intake.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.GmailAttachmentIndex.Fixture

  @manifest "manifest.json"

  @impl true
  def definition do
    %{
      id: "gmail-attachment-index",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.gmail_attachment_index.import")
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

        Agent.with_fixture(&run(&1, root, opts), %{mail: [root: root]})
      after
        File.rm_rf(root)
      end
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
