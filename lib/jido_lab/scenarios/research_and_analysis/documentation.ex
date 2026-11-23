defmodule Jido.Lab.Journeys.ResearchAndAnalysis.Documentation do
  alias Jido.AI.InferenceClient.Selection
  alias ReqLLM.{Context, Response}

  @schema %{
    "type" => "object",
    "required" => ~w(tool arguments source),
    "properties" => %{
      "tool" => %{"type" => "string"},
      "arguments" => %{"type" => "object"},
      "source" => %{"type" => "string"}
    }
  }

  def answer(%{question: question, mode: mode}, %{
        guide: guide,
        questions: questions,
        model: model
      }) do
    client = Selection.client!(%{jido_ai_inference_client: model})
    input = Jason.encode!(%{guide: guide, question: question})
    context = Context.new([Context.user(input)])

    with {:ok, response} <-
           client.generate_object("lab:docs-reader", context, @schema, mode: mode) do
      plan = Response.object(response)
      {:ok, %{plan: plan, mismatches: grade(questions, question, plan)}}
    end
  end

  defp grade(questions, question, plan) do
    {_question, tool, arguments, source} = List.keyfind(questions, question, 0)

    for {field, expected} <- [{"tool", tool}, {"arguments", arguments}, {"source", source}],
        Map.get(plan, field) !== expected,
        do: field
  end
end
