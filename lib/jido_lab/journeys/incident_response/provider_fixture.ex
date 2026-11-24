defmodule Jido.Lab.Journeys.IncidentResponse.ProviderFixture do
  @moduledoc "Captures handover receipts and approved remediation requests."
  alias Jido.Lab.ConnectFixture

  def start(id), do: Agent.start_link(fn -> %{handover: [], writes: []} end, name: name(id))
  def name(id), do: {:global, {__MODULE__, id}}
  def snapshot(journal), do: Agent.get(journal, & &1)

  def services(id, journal, realm) do
    %{
      realm: realm,
      room: "42",
      chat:
        Jido.Chat.Client.new!(Jido.Chat.Telegram.Adapter,
          id: "incident-telegram",
          credentials: %{token: id},
          transport: __MODULE__
        ),
      github: %{
        queue: "lab/remediation",
        options: ConnectFixture.github_options("lab-incident"),
        transport: [plug: &respond(&1, journal)]
      }
    }
  end

  def call(id, "sendMessage", %{"chat_id" => "42", "text" => text}, _) do
    Agent.update(name(id), &%{&1 | handover: [text | &1.handover]})
    {:ok, %{"message_id" => 88, "chat" => %{"id" => 42}, "text" => text}}
  end

  defp respond(
         %Plug.Conn{method: "GET", request_path: "/repos/lab/" <> component} = conn,
         _journal
       )
       when component in ["database", "gateway"] do
    json(conn, 200, %{
      id: if(component == "database", do: 10, else: 11),
      name: component,
      full_name: "lab/" <> component,
      archived: false,
      html_url: "https://github.example.invalid/lab/" <> component
    })
  end

  defp respond(
         %Plug.Conn{method: "POST", request_path: "/repos/lab/remediation/issues"} = conn,
         journal
       ) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    input = body |> Jason.decode!() |> Map.fetch!("body") |> Jason.decode!()
    Agent.update(journal, &%{&1 | writes: [input | &1.writes]})

    json(conn, 201, %{
      number: 71,
      title: "Approved incident remediation",
      state: "open",
      html_url: "https://github.example.invalid/lab/remediation/issues/71"
    })
  end

  defp json(conn, status, payload) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status, Jason.encode!(payload))
  end
end
