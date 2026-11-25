defmodule Jido.Lab.Journeys.ContentPublishing.ProviderFixture do
  @moduledoc "Keeps source and announcement state across the Lab runner restart."

  alias Jido.Chat
  alias Jido.Lab.ConnectFixture

  @repo "lab/releases"
  @tag_name "v1.0.0"

  def start(id) do
    Agent.start_link(
      fn ->
        %{
          revoked: false,
          body: "New export format.",
          sends: [],
          deletes: [],
          removed: [],
          sources: [],
          lose_send_reply?: false
        }
      end,
      name: name(id)
    )
  end

  def name(id), do: {:global, {__MODULE__, id}}

  def bindings(id, journal) do
    chat =
      Chat.Client.new!(Chat.Telegram.Adapter,
        id: "release-chat",
        credentials: %{token: id},
        transport: __MODULE__
      )

    source = %{
      repo: @repo,
      tag: @tag_name,
      options: ConnectFixture.github_options("lab-release-source"),
      transport: [plug: &respond(&1, journal)]
    }

    %{chat: chat, source: source, first_room: "42", second_room: "84"}
  end

  def revoke(journal), do: Agent.update(journal, &%{&1 | revoked: true})
  def revise(journal, body), do: Agent.update(journal, &%{&1 | body: body})
  def lose_send_reply(journal), do: Agent.update(journal, &%{&1 | lose_send_reply?: true})
  def snapshot(journal), do: Agent.get(journal, & &1)

  def call(run, "sendMessage", %{"chat_id" => room, "text" => text}, _opts) do
    Agent.get_and_update(name(run), fn state ->
      id = length(state.sends) + 101
      reply = %{"message_id" => id, "chat" => %{"id" => String.to_integer(room)}, "text" => text}
      delivery = %{room: room, id: Integer.to_string(id), text: text}

      result =
        if state.lose_send_reply?, do: {:error, {:unknown, :timeout, %{}}}, else: {:ok, reply}

      {result, %{state | sends: state.sends ++ [delivery], lose_send_reply?: false}}
    end)
  end

  def call(run, "deleteMessage", %{"chat_id" => room, "message_id" => id}, _opts) do
    key = %{room: room, id: id}

    Agent.get_and_update(name(run), fn state ->
      next = %{state | deletes: state.deletes ++ [key]}

      cond do
        key in state.removed ->
          {{:error, {:rejected, :not_found}}, next}

        Enum.any?(state.sends, &(Map.take(&1, [:room, :id]) == key)) ->
          {{:error, {:unknown, :timeout, %{}}}, %{next | removed: [key | state.removed]}}

        true ->
          {{:error, {:rejected, :forbidden}}, next}
      end
    end)
  end

  defp respond(%Plug.Conn{request_path: "/repos/" <> path} = conn, journal) do
    case String.split(path, "/") do
      [owner, repo, "releases"] -> release_feed(conn, journal, owner <> "/" <> repo)
      [_, _, "tags"] -> json(conn, [])
    end
  end

  defp release_feed(conn, journal, repo) do
    state = Agent.get_and_update(journal, &{&1, %{&1 | sources: &1.sources ++ [repo]}})

    releases =
      if state.revoked,
        do: [],
        else: [%{id: 81, tag_name: @tag_name, draft: false, body: state.body}]

    json(conn, releases)
  end

  defp json(conn, payload) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(200, Jason.encode!(payload))
  end
end
