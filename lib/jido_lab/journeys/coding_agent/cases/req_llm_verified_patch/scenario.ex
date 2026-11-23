defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMVerifiedPatch do
  alias Jido.Lab.{Evidence, Inference}
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step

  @focus "reasoning Jido.AI.Reasoning.ReAct"

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../patch_fixture.ex",
      "../../workspace.ex",
      "../../fixtures/map_access.ex.txt",
      "../../fixtures/LICENSE.txt"
    ],
    definition: %{
      id: "req-llm-verified-patch",
      primary_agent: %{module: Agent, file: "agent.ex", focus: @focus},
      summary: "Find and fix a ReqLLM regression in a memory Realm, then verify the diff.",
      packages: ~w(jido jido_realm req_llm),
      fields: [
        %{
          id: "inference",
          label: "Inference",
          default: "Offline fixture",
          choices: ["Offline fixture", "Lab Settings"]
        }
      ],
      fixture: "Two-file ReqLLM snapshot in an isolated memory Realm",
      check_note: "Compare the edited source with the expected fix and check the other file."
    }

  @options [temperature: 0.0, max_tokens: 768, receive_timeout: 20_000, max_retries: 0]

  @impl true
  def setup(%{"inference" => "Lab Settings"}) do
    case Inference.agent_options(@options) do
      {:ok, spec, options} -> setup_model(spec, options, spec)
      {:error, :offline} -> {:error, "Choose an inference model in Lab Settings first."}
    end
  end

  def setup(_inputs) do
    prepare(%{}, "Offline fixture", %{jido_ai_inference_client: PatchFixture})
  end

  @doc false
  def setup_model(model, options, label) do
    prepare(%{model: model, options: Map.new(Keyword.merge(@options, options))}, label, %{})
  end

  defp prepare(request, inference, context) do
    with {:ok, workspace} <- Workspace.start() do
      {:ok,
       Map.merge(workspace, %{
         request: request,
         inference: inference,
         call_options: [context: context, timeout: 260_000]
       })}
    end
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  @impl true
  def steps do
    issue = PatchFixture.issue()

    [
      %Step{
        label: "Fix get_raw and verify the diff",
        signal:
          {"jido.ai.request",
           fn state -> Agent.request_signal!(Map.put(state.request, :input, issue)) end},
        call_options: & &1.call_options,
        observe: fn state, _reply -> check_patch(state, issue) end
      }
    ]
  end

  defp check_patch(workspace, issue) do
    path = Workspace.target()
    before = workspace.before
    expected = PatchFixture.apply_fix(before[path].content)

    with {:ok, after_edit} <- Workspace.observe(workspace),
         :ok <- check_change(before, after_edit, path, expected) do
      {:ok, workspace,
       %Evidence{
         source: %{file: "agent.ex", focus: @focus},
         values: [
           {"Issue", String.trim(issue)},
           {"Inference", workspace.inference},
           {"File", path},
           {"Before revision", before[path].revision},
           {"Expected change", PatchFixture.expected_change()},
           {"Observed revision", after_edit[path].revision},
           {"Observed diff", diff(before[path].content, after_edit[path].content)},
           {"Other files", "Unchanged"}
         ]
       }}
    end
  end

  defp check_change(before, after_edit, path, expected) do
    cond do
      before[path].revision == after_edit[path].revision ->
        {:error, {:file_unchanged, path}}

      Map.delete(before, path) != Map.delete(after_edit, path) ->
        {:error, :unexpected_changes_to_other_files}

      true ->
        with {:ok, expected_ast} <- syntax(expected),
             {:ok, ^expected_ast} <- syntax(after_edit[path].content) do
          :ok
        else
          {:ok, _} -> {:error, {:unexpected_patch, path}}
          {:error, _} = error -> error
        end
    end
  end

  defp syntax(source) do
    with {:ok, ast} <- Code.string_to_quoted(source) do
      {:ok,
       Macro.prewalk(ast, fn
         {name, meta, args} when is_list(meta) -> {name, Keyword.delete(meta, :line), args}
         node -> node
       end)}
    end
  end

  defp diff(before, after_edit) do
    before
    |> String.split("\n")
    |> List.myers_difference(String.split(after_edit, "\n"))
    |> Enum.flat_map(fn
      {:del, lines} -> Enum.map(lines, &("-" <> &1))
      {:ins, lines} -> Enum.map(lines, &("+" <> &1))
      {:eq, _lines} -> []
    end)
    |> Enum.join("\n")
  end
end
