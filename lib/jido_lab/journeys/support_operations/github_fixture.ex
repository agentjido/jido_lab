defmodule Jido.Lab.Journeys.SupportOperations.GitHubFixture do
  @moduledoc "Captures issue requests at the provider boundary."

  alias Jido.Lab.ConnectFixture

  def start(id), do: Agent.start_link(fn -> [] end, name: name(id))
  def name(id), do: {:global, {__MODULE__, id}}
  def issues(id), do: Agent.get(name(id), & &1)

  def github(id) do
    %{
      repo: "lab/support",
      options: ConnectFixture.github_options("lab-support"),
      transport: [plug: &request(&1, id)]
    }
  end

  defp request(%Plug.Conn{method: "POST", request_path: "/repos/lab/support/issues"} = conn, id) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    %{"title" => title, "body" => fields} = Jason.decode!(body)
    issue = %{title: title, fields: Jason.decode!(fields)}
    Agent.update(name(id), &[issue | &1])

    response = %{
      number: 73,
      title: title,
      state: "open",
      html_url: "https://github.example.invalid/lab/support/issues/73"
    }

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(201, Jason.encode!(response))
  end
end
