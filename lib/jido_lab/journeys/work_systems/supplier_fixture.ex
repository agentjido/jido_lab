defmodule Jido.Lab.Journeys.WorkSystems.SupplierFixture do
  @moduledoc "Captures supplier requests through a fixture GitHub issue queue."

  alias Jido.Lab.ConnectFixture

  @repo "lab/stockroom"

  def connection(journal) do
    %{
      repo: @repo,
      options: ConnectFixture.github_options("lab-stockroom-supplier"),
      transport: [plug: &request(&1, journal)]
    }
  end

  defp request(
         %Plug.Conn{method: "POST", request_path: "/repos/" <> @repo <> "/issues"} = conn,
         journal
       ) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    request = body |> Jason.decode!() |> Map.fetch!("body") |> Jason.decode!()

    number =
      Agent.get_and_update(journal, fn requests ->
        number = length(requests) + 1
        {number, requests ++ [Map.put(request, "number", number)]}
      end)

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(
      201,
      Jason.encode!(%{
        number: number,
        title: "Stockroom purchase request",
        html_url: "https://github.example.invalid/#{@repo}/issues/#{number}",
        state: "open"
      })
    )
  end
end
