defmodule Jido.Lab.Journeys.SoftwareDelivery.ProviderFixture do
  @moduledoc "Records GitHub drafts and Telegram replies outside the factory runner."

  alias Jido.Lab.{ConnectFixture, GitFixture}

  @repo "lab/software-factory"
  @path "/repos/#{@repo}/pulls"

  def start(message_id, failure) do
    Agent.start_link(
      fn -> %{failure: failure, creates: 0, reads: 0, drafts: [], replies: [], attempts: []} end,
      name: {:global, {__MODULE__, message_id}}
    )
  end

  def snapshot(journal), do: Agent.get(journal, & &1)

  def github(journal, checkout) do
    %{
      repo: @repo,
      owner: "lab",
      head: "candidate",
      options: ConnectFixture.github_options("lab-factory-github"),
      transport: [plug: &github_request(&1, journal, checkout)]
    }
  end

  def call(
        "fixture",
        "sendMessage",
        %{"chat_id" => room, "reply_parameters" => %{"message_id" => reply_to}} = payload,
        _opts
      ) do
    case :global.whereis_name({__MODULE__, String.to_integer(reply_to)}) do
      :undefined ->
        {:error, :unknown_fixture_conversation}

      journal ->
        Agent.update(journal, &%{&1 | replies: [payload | &1.replies]})

        {:ok,
         %{
           "message_id" => 900,
           "chat" => %{"id" => String.to_integer(room)},
           "text" => payload["text"]
         }}
    end
  end

  defp github_request(%Plug.Conn{method: "GET", request_path: @path} = conn, journal, _checkout) do
    conn = Plug.Conn.fetch_query_params(conn)

    if Map.take(conn.query_params, ["head", "base"]) == %{
         "head" => "lab:candidate",
         "base" => "main"
       } do
      drafts = Agent.get_and_update(journal, &{&1.drafts, %{&1 | reads: &1.reads + 1}})
      json(conn, 200, drafts)
    else
      json(conn, 400, %{message: "Expected the candidate head and base query"})
    end
  end

  defp github_request(%Plug.Conn{method: "POST", request_path: @path} = conn, journal, checkout) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    attrs = Jason.decode!(body)
    {:ok, sha} = GitFixture.resolve(checkout, attrs["head"])

    draft = %{
      "id" => 730,
      "number" => 73,
      "html_url" => "https://github.example.invalid/#{@repo}/pull/73",
      "title" => attrs["title"],
      "body" => attrs["body"],
      "state" => "open",
      "draft" => attrs["draft"],
      "head" => %{"sha" => sha, "ref" => attrs["head"]},
      "base" => %{"ref" => attrs["base"]}
    }

    {status, response} =
      Agent.get_and_update(journal, fn state ->
        next = %{state | creates: state.creates + 1, attempts: [attrs | state.attempts]}

        case {state.creates, state.failure, state.drafts} do
          {0, "before-create", []} ->
            {{502, %{message: "Provider reply lost"}}, next}

          {0, "after-create", []} ->
            {{502, %{message: "Provider reply lost"}}, %{next | drafts: [draft]}}

          {_, _, []} ->
            {{201, draft}, %{next | drafts: [draft]}}

          _ ->
            {{422, %{message: "A draft already exists"}}, next}
        end
      end)

    json(conn, status, response)
  end

  defp json(conn, status, body) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status, Jason.encode!(body))
  end
end
