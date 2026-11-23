defmodule Jido.Lab.Journeys.TeamCommunication.SlackMention do
  alias Jido.Chat

  def reply(state, %{"room_id" => room, "thread_id" => thread}, client) do
    with {:ok, _} <-
           Chat.send_text(client, room, "The fixture service is ready.", thread_id: thread) do
      {:ok, %{state | replies: state.replies + 1}}
    end
  end
end
