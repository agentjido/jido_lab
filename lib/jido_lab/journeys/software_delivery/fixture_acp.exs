defmodule FactoryACP do
  def run(checkout) do
    case IO.read(:line) do
      :eof -> :ok
      {:error, reason} -> exit(reason)
      line -> line |> :json.decode() |> dispatch(checkout)
    end
  end

  defp dispatch(%{"method" => "initialize", "id" => id, "params" => params}, checkout) do
    reply(id, %{
      protocolVersion: params["protocolVersion"],
      agentCapabilities: %{sessionCapabilities: %{close: %{}}},
      agentInfo: %{name: "factory-fixture", version: "1.0"}
    })

    run(checkout)
  end

  defp dispatch(%{"method" => "session/new", "id" => id, "params" => %{"cwd" => checkout}}, _) do
    reply(id, %{sessionId: "factory-worker"})
    run(checkout)
  end

  defp dispatch(%{"method" => "session/prompt", "id" => id}, checkout) do
    File.write!(Path.join(checkout, "README.md"), "\nSetup instructions added.\n", [:append])

    emit(%{
      method: "session/update",
      params: %{
        sessionId: "factory-worker",
        update: %{
          sessionUpdate: "agent_message_chunk",
          content: %{type: "text", text: "Added instructions to README.md."}
        }
      }
    })

    reply(id, %{stopReason: "end_turn"})
    run(checkout)
  end

  defp dispatch(%{"method" => "session/close", "id" => id}, _checkout), do: reply(id, %{})
  defp dispatch(_message, checkout), do: run(checkout)

  defp reply(id, result), do: emit(%{id: id, result: result})
  defp emit(message), do: IO.puts(:json.encode(Map.put(message, :jsonrpc, "2.0")))
end

FactoryACP.run(nil)
