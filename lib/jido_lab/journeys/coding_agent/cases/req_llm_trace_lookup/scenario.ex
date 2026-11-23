defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookup do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step
  alias __MODULE__.ModelFixture

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../workspace.ex",
      "../../fixtures/map_access.ex.txt"
    ],
    definition: %{
      id: "req-llm-trace-lookup",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: "reasoning Jido.AI.Reasoning.ReAct"
      },
      summary: "Use the coding agent to explain the nil and false branches in get_raw/3.",
      packages: ~w(jido jido_realm req_llm),
      fixture: "Read-only memory Realm and scripted inference"
    }

  @impl true
  def setup(_inputs), do: Workspace.start(grants: [:read])

  @impl true
  def steps do
    question = """
    Search for get_raw and read its implementation. Explain which fallbacks
    apply for nil and false in the atom-key clause. Return JSON with file,
    nil_line, false_line, nil_result, and false_result. Make no edits.
    """

    [
      %Step{
        label: "Trace the atom-key fallbacks",
        signal: Agent.request_signal!(%{input: question}),
        call_options: Workspace.inference_options(ModelFixture),
        observe: &check_citations/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_citations(workspace, %{status: :completed, output: output, tool_calls: 2})
       when is_binary(output) do
    path = Workspace.target()
    lines = String.split(workspace.before[path].content, "\n")

    with {:ok,
          %{
            "file" => ^path,
            "nil_line" => nil_line,
            "false_line" => false_line,
            "nil_result" => "string key or default",
            "false_result" => "default"
          }} <- Jason.decode(output),
         true <- cites?(lines, nil_line, "nil -> Map.get(map, Atom.to_string(key), default)"),
         true <- cites?(lines, false_line, "value -> value || default"),
         :ok <- Workspace.check_unchanged(workspace) do
      {:ok, workspace,
       [
         {"Source", path},
         {"Nil fallback", "Line #{nil_line}: string key or default"},
         {"False fallback", "Line #{false_line}: default"},
         {"Fixture files", "Unchanged"}
       ]}
    else
      {:error, _} = error -> error
      _ -> {:error, :incorrect_source_citations}
    end
  end

  defp check_citations(_workspace, reply), do: {:error, {:unexpected_ai_reply, reply}}

  defp cites?(lines, number, text) when is_integer(number) and number > 0 do
    lines |> Enum.at(number - 1, "") |> String.trim() == text
  end

  defp cites?(_lines, _number, _text), do: false

  defmodule ModelFixture do
    @moduledoc false
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user}), do: {:tool, "grep", %{query: "def get_raw"}}

    defp reply(%{name: "grep", content: [%{text: text}]}) do
      case Jason.decode(text) do
        {:ok, %{"matches" => [%{"path" => path} | _]}} -> {:tool, "read", %{path: path}}
        _ -> {:error, :expected_search_match}
      end
    end

    defp reply(%{name: "read", content: [%{text: text}]}) do
      with {:ok, %{"path" => path, "content" => content}} <- Jason.decode(text),
           lines = String.split(content, "\n"),
           nil_index when is_integer(nil_index) <-
             Enum.find_index(
               lines,
               &String.contains?(&1, "nil -> Map.get(map, Atom.to_string(key), default)")
             ),
           false_index when is_integer(false_index) <-
             Enum.find_index(lines, &String.contains?(&1, "value -> value || default")) do
        {:text,
         Jason.encode!(%{
           file: path,
           nil_line: nil_index + 1,
           false_line: false_index + 1,
           nil_result: "string key or default",
           false_result: "default"
         })}
      else
        _ -> {:error, :expected_lookup_source}
      end
    end

    defp reply(_message), do: {:error, :unexpected_fixture_turn}
  end
end
