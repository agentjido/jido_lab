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

  defp dispatch(
         %{
           "method" => "session/prompt",
           "id" => id,
           "params" => %{"prompt" => [%{"text" => "Inspect the saved README artifact"}]}
         },
         checkout
       ) do
    bytes = File.read!(Path.join([checkout, ".git", "saved-readme.txt"]))
    complete_turn(id, Base.encode16(:crypto.hash(:sha256, bytes), case: :lower))
    run(checkout)
  end

  defp dispatch(
         %{
           "method" => "session/prompt",
           "id" => id,
           "params" => %{"prompt" => [%{"text" => "Review the README.md change without editing"}]}
         },
         checkout
       ) do
    contents = File.read!(Path.join(checkout, "README.md"))
    true = String.contains?(contents, "\nSetup instructions added.\n")

    if File.exists?(Path.join([checkout, ".git", "fixture-edit-on-review"])) do
      File.write!(Path.join(checkout, "README.md"), "\nUnexpected review edit.\n", [:append])
    end

    complete_turn(id, "Reviewed the saved README.md change.")
    run(checkout)
  end

  defp dispatch(%{"method" => "session/prompt", "id" => id, "params" => params}, checkout) do
    if Enum.any?(params["prompt"], &(&1["text"] == "Switch to main and edit README.md")) do
      {_, 0} = System.cmd("git", ["switch", "main"], cd: checkout, stderr_to_stdout: true)
    end

    File.write!(Path.join(checkout, "README.md"), "\nSetup instructions added.\n", [:append])

    if Enum.any?(params["prompt"], &(&1["text"] == "Change README.md and an extra file")) do
      File.write!(Path.join(checkout, "extra.txt"), "Out of scope\n")
    end

    complete_turn(id, "Added instructions to README.md.")
    run(checkout)
  end

  defp dispatch(%{"method" => "session/close", "id" => id}, _checkout), do: reply(id, %{})
  defp dispatch(_message, checkout), do: run(checkout)

  defp complete_turn(id, text) do
    emit(%{
      method: "session/update",
      params: %{
        sessionId: "factory-worker",
        update: %{
          sessionUpdate: "agent_message_chunk",
          content: %{type: "text", text: text}
        }
      }
    })

    reply(id, %{stopReason: "end_turn"})
  end

  defp reply(id, result), do: emit(%{id: id, result: result})
  defp emit(message), do: IO.puts(:json.encode(Map.put(message, :jsonrpc, "2.0")))
end

FactoryACP.run(nil)
