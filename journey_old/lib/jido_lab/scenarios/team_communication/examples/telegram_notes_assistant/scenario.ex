defmodule Jido.Lab.TelegramNotesAssistant do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../telegram_notes.ex", "../../../../chat/telegram/fixture.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.{AgentServer, Chat}
  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.Chat.Telegram.Fixture

  @note "Schedule the printer service on Friday."

  @impl true
  def definition do
    %{
      id: "telegram-notes-assistant",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      summary: "Restore a Telegram note after an agent restart and keep chat files separate.",
      packages: ~w(jido jido_chat jido_realm),
      fixture: "Two Telegram chats, Local file Realms, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Save the note, restart, and ask from two chats", &prove/1}]

  def exercise do
    root = Path.join(System.tmp_dir!(), "lab-telegram-notes-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        Fixture.with_delivery_ids(&process_chats(root, &1, &2))
      after
        File.rm_rf(root)
      end
    end
  end

  defp process_chats(root, owner_read_id, other_read_id) do
    client =
      Chat.Client.new!(Chat.Telegram.Adapter,
        id: "lab-notes",
        credentials: %{token: "fixture"},
        transport: Fixture
      )

    owner_update = Fixture.update(owner_read_id, 42, "show note", type: "private")
    other_update = Fixture.update(other_read_id, 84, "show note", type: "private", sender: 84)

    with {:ok, initial} <-
           with_chat_agent(root, "42", fn server ->
             save = Fixture.update(owner_read_id + 2, 42, "note: " <> @note, type: "private")

             with {:ok, :saved} <- deliver(server, client, save), do: {:ok, server}
           end),
         false <- Process.alive?(initial),
         {:ok, :found} <-
           with_chat_agent(root, "42", fn server ->
             deliver(server, client, owner_update)
           end),
         {:ok, :absent} <-
           with_chat_agent(root, "84", fn server ->
             with {:error, %{message: "Chat does not own this file Realm"}} <-
                    deliver(server, client, owner_update) do
               deliver(server, client, other_update)
             end
           end),
         {:ok, owner} <- collect_reply(owner_read_id),
         {:ok, other} <- collect_reply(other_read_id),
         {:ok, stored_note} <- File.read(Path.join([root, "42", "note.txt"])),
         [] <- File.ls!(Path.join(root, "84")) do
      {:ok, %{owner: owner, other: other, stored_note: stored_note}}
    else
      other -> {:error, {:notes_assistant_failed, other}}
    end
  end

  defp with_chat_agent(root, room, run) do
    chat_root = Path.join(root, room)

    with :ok <- File.mkdir_p(chat_root) do
      JourneyAgent.with_fixture(run,
        state: %{chat_id: room},
        bindings: %{notes: [root: chat_root]}
      )
    end
  end

  defp deliver(server, client, raw) do
    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, raw) do
      case AgentServer.call(server, signal, context: %{chat_example: :notes, client: client}) do
        {:ok, %{status: :committed, reply: %{data: %{status: status}}}} -> {:ok, status}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end
  end

  defp collect_reply(id) do
    receive do
      {Fixture, ^id, reply} -> {:ok, reply}
    after
      2_000 -> {:error, :note_reply_missing}
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the owner finds the stored note and the second chat sees no note.",
             evidence,
             "Only the original chat received the stored note."
           ) do
      {:ok, state,
       [
         {"Original chat", evidence.owner["text"]},
         {"Other chat", evidence.other["text"]},
         {"Scripted model review", review}
       ]}
    end
  end
end
