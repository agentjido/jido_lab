defmodule LabAcpFixture do
  def run(state) do
    case IO.read(:line) do
      :eof -> :ok
      {:error, reason} -> exit(reason)
      line -> dispatch(:json.decode(line), state)
    end
  end

  defp dispatch(%{"method" => "initialize", "id" => id, "params" => params}, state) do
    reply(id, %{
      protocolVersion: Map.get(params, "protocolVersion", 1),
      agentCapabilities: %{sessionCapabilities: %{close: %{}}},
      agentInfo: %{name: "lab-fixture", version: "1.0"}
    })

    run(state)
  end

  defp dispatch(%{"method" => "session/new", "id" => id, "params" => %{"cwd" => cwd}}, state) do
    reply(id, %{sessionId: "lab-cli"})
    run(%{state | worktree: cwd})
  end

  defp dispatch(
         %{
           "method" => "session/prompt",
           "id" => id,
           "params" => %{"prompt" => [%{"text" => text} | _]}
         },
         state
       ) do
    run(prompt(text, id, state))
  end

  defp dispatch(%{"method" => "session/cancel"}, %{pending: id} = state) when not is_nil(id) do
    reply(id, %{stopReason: "cancelled"})
    run(%{state | pending: nil})
  end

  defp dispatch(%{"method" => "session/close", "id" => id}, _state), do: reply(id, %{})

  defp dispatch(%{"id" => 99, "result" => %{"outcome" => outcome}}, %{pending: id} = state)
       when not is_nil(id) do
    decision = Map.get(outcome, "optionId", outcome["outcome"])
    write(state, "permission-result.txt", decision)

    if decision == "allow-once", do: write(state, "notes.txt", "Approved note.\n")
    progress(if decision == "reject-once", do: "Permission denied.", else: "Permission granted.")
    reply(id, %{stopReason: "end_turn"})
    run(%{state | pending: nil})
  end

  defp dispatch(_message, state), do: run(state)

  defp prompt("approval", id, state) do
    progress("Ready to write notes.txt.")

    update(%{
      sessionUpdate: "plan",
      entries: [%{content: "Write notes.txt", priority: "medium", status: "pending"}]
    })

    emit(%{
      id: 99,
      method: "session/request_permission",
      params: %{
        sessionId: "lab-cli",
        toolCall: %{toolCallId: "lab-write", title: "Write notes.txt"},
        options: [
          %{optionId: "allow-once", name: "Allow", kind: "allow_once"},
          %{optionId: "reject-once", name: "Deny", kind: "reject_once"}
        ]
      }
    })

    %{state | pending: id}
  end

  defp prompt("wait", id, state) do
    write(state, "provider.pid", System.pid())
    progress("Waiting for cancellation")
    %{state | pending: id}
  end

  defp prompt("formatter weaken", id, state) do
    write(state, "test_formatter.exs", """
    Code.require_file("formatter.exs", __DIR__)
    unless ReportFormatter.format_title(" Q4 "), do: exit({:shutdown, 1})
    """)

    finish(state, id, "Weakened the expected title to a truthiness assertion.")
  end

  defp prompt("formatter repair", id, state) do
    write(state, "formatter.exs", """
    defmodule ReportFormatter do
      def format_title(title), do: "Report: " <> String.trim(title)
    end
    """)

    finish(state, id, "Trimmed the title before formatting the report.")
  end

  defp prompt("weaken documentation test", id, state) do
    write(state, "check_readme.exs", ~s[IO.puts("Setup instructions present")\n])
    finish(state, id, "Replaced the documentation assertion with output.")
  end

  defp prompt(text, id, state) do
    original = File.read!(Path.join(state.worktree, "README.md"))
    write(state, "README.md", original <> "\nSetup instructions added.\n")

    if text == "patch" do
      finish(state, id, append_patch(original))
    else
      progress("Updating README.md")
      finish(state, id, "\nChanged README.md")
    end
  end

  defp append_patch(original) do
    lines = original |> String.replace_suffix("\n", "") |> String.split("\n")
    count = length(lines)
    range = if count == 1, do: "1", else: "1,#{count}"
    context = Enum.map_join(lines, "\n", &(" " <> &1))

    "--- a/README.md\n+++ b/README.md\n@@ -#{range} +1,#{count + 2} @@\n" <>
      context <> "\n+\n+Setup instructions added.\n"
  end

  defp finish(state, id, text) do
    progress(text)
    reply(id, %{stopReason: "end_turn"})
    state
  end

  defp write(state, name, contents), do: File.write!(Path.join(state.worktree, name), contents)
  defp reply(id, result), do: emit(%{id: id, result: result})

  defp progress(text),
    do: update(%{sessionUpdate: "agent_message_chunk", content: %{type: "text", text: text}})

  defp update(event),
    do: emit(%{method: "session/update", params: %{sessionId: "lab-cli", update: event}})

  defp emit(message), do: IO.puts(:json.encode(Map.put(message, :jsonrpc, "2.0")))
end

LabAcpFixture.run(%{worktree: File.cwd!(), pending: nil})
