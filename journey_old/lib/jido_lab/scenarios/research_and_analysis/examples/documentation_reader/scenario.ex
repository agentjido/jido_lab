defmodule Jido.Lab.DocumentationReader do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../documentation.ex"]

  alias Jido.Lab.Journeys.ResearchAndAnalysis.Agent

  alias Jido.Lab.DocumentationReader.Model

  @guide_path Path.join(__DIR__, "guide.md")
  @external_resource @guide_path
  @guide File.read!(@guide_path)
  @api "https://ratstack.sh/openapi.json"
  @source "https://ratstack.sh/llms.txt"

  @questions [
    {"Find one document about cartridges.", "search", %{"query" => "cartridges", "limit" => 1},
     @api},
    {"Open the search result with ID lore.context-and-requirements.", "read",
     %{"id" => "lore.context-and-requirements"}, @api},
    {"Find lore pages that link to hateoas.", "backlinks", %{"slug" => "hateoas"}, @source},
    {"Find the direct neighbors of durability.", "neighbors",
     %{"slug" => "durability", "depth" => 1}, @source},
    {"Connect cartridges to hexagonal-architecture.", "path",
     %{"from" => "cartridges", "to" => "hexagonal-architecture"}, @source}
  ]

  @impl true
  def definition do
    %{
      id: "agent-documentation-reader",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.documentation_reader.ask")
      },
      summary: "Choose five documented tools with exact inputs and source links.",
      packages: ~w(jido),
      source_url: @source,
      fixture: "Local Rat Stack Markdown guide and scripted model plans"
    }
  end

  @impl true
  def steps, do: [{"Read the guide and answer five tool questions", &prove/1}]

  def questions, do: Enum.map(@questions, &elem(&1, 0))

  def exercise(question, mode \\ :reference) do
    Agent.with_fixture(fn agent ->
      case Jido.AgentServer.call(agent, Agent.ask_signal!(%{question: question, mode: mode}),
             context: %{guide: @guide, questions: @questions, model: Model}
           ) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove(state) do
    proofs = Enum.map(questions(), &{&1, exercise(&1)})

    case Enum.find(proofs, fn {_question, reply} ->
           not match?({:ok, %{mismatches: []}}, reply)
         end) do
      nil ->
        evidence =
          Enum.map(proofs, fn {question, {:ok, %{plan: plan}}} ->
            {question, "#{plan["tool"]} #{Jason.encode!(plan["arguments"])}\n#{plan["source"]}"}
          end)

        {:ok, state, evidence ++ [{"Exact matches", "5 of 5"}]}

      failed ->
        {:error, {:documentation_plan_mismatch, failed}}
    end
  end
end
