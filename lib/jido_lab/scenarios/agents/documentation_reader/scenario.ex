defmodule Jido.Lab.DocumentationReader do
  use Jido.Lab.Scenario

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.Runtime
  alias Jido.Lab.DocumentationReader.Model
  alias ReqLLM.{Context, Response}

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

  @schema %{
    "type" => "object",
    "required" => ~w(tool arguments source),
    "properties" => %{
      "tool" => %{"type" => "string"},
      "arguments" => %{"type" => "object"},
      "source" => %{"type" => "string"}
    }
  }

  defmodule Reader do
    use Jido.Agent, name: "lab_documentation_reader"

    routes do
      signal_source("/lab/documentation-reader")

      route "lab.documentation_reader.ask", as: :ask do
        action input,
          schema: Jido.Joi.object(%{question: Jido.Joi.string(), mode: Jido.Joi.atom()}) do
          Jido.Lab.DocumentationReader.answer(input)
        end

        state(:unchanged)
        reply("lab.documentation_reader.answered", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "agent-documentation-reader",
      primary_agent: %{
        module: Jido.Lab.DocumentationReader.Reader,
        file: "scenario.ex",
        focus: "defmodule Reader do"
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
    Runtime.with_agent(Reader, fn agent ->
      case Jido.AgentServer.call(agent, Reader.ask_signal!(%{question: question, mode: mode})) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  def answer(%{question: question, mode: mode}) do
    client = Selection.client!(%{jido_ai_inference_client: Model})
    input = Jason.encode!(%{guide: @guide, question: question})
    context = Context.new([Context.user(input)])

    with {:ok, response} <-
           client.generate_object("lab:docs-reader", context, @schema, mode: mode) do
      plan = Response.object(response)
      {:ok, %{plan: plan, mismatches: grade(question, plan)}}
    end
  end

  defp grade(question, plan) do
    {_question, tool, arguments, source} = List.keyfind(@questions, question, 0)

    for {field, expected} <- [{"tool", tool}, {"arguments", arguments}, {"source", source}],
        Map.get(plan, field) !== expected,
        do: field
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
