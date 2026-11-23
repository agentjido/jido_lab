defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.CallModel do
  use Jido.Action,
    name: "lab_council_call_model",
    schema:
      Jido.Joi.object(%{
        model: Jido.Joi.string(),
        question: Jido.Joi.string(),
        cap: Jido.Joi.integer(gte: 1),
        members: Jido.Joi.list(Jido.Joi.map()) |> Jido.Joi.default([])
      }),
    output_schema: Jido.Joi.object(%{answer: Jido.Joi.string(), cost: Jido.Joi.integer(gte: 0)})

  alias Jido.AI.InferenceClient.Selection
  alias ReqLLM.{Context, Response}

  @impl true
  def run(%{model: model, question: question, cap: cap, members: members}, context) do
    client = Selection.client!(context)
    candidates = Enum.map(members, & &1.value.answer)

    prompt =
      Context.new([Context.user(Jason.encode!(%{question: question, candidates: candidates}))])

    with {:ok, response} <- client.generate_text(model, prompt, max_tokens: div(cap, 10)),
         {:ok, cost} <- cost_within_cap(response, cap) do
      {:ok, %{answer: Response.text(response), cost: cost}}
    end
  end

  defp cost_within_cap(%{usage: %{total_cost: dollars}}, cap)
       when is_number(dollars) and dollars >= 0 do
    cost = round(dollars * 1_000_000)

    if cost <= cap do
      {:ok, cost}
    else
      {:error, Jido.Error.execution_error("Model exceeded its cost cap", cost: cost, cap: cap)}
    end
  end

  defp cost_within_cap(_response, _cap),
    do: {:error, Jido.Error.execution_error("Model did not report a cost")}
end

defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Council do
  alias Jido.Lab.EveTemplates.EveLlmCouncilTemplate.CallModel

  use Jido.Flow,
    name: "lab_compare_model_council",
    schema: Jido.Joi.object(%{question: Jido.Joi.string(), cap: Jido.Joi.integer(gte: 1)}),
    output_schema:
      Jido.Joi.object(%{members: Jido.Joi.list(Jido.Joi.map()), judge: Jido.Joi.map()})

  flow do
    parallel "members" do
      action("a", CallModel,
        params: %{model: "lab:a", question: input(:question), cap: input(:cap)}
      )

      action("b", CallModel,
        params: %{model: "lab:b", question: input(:question), cap: input(:cap)}
      )

      action("c", CallModel,
        params: %{model: "lab:c", question: input(:question), cap: input(:cap)}
      )

      action("d", CallModel,
        params: %{model: "lab:d", question: input(:question), cap: input(:cap)}
      )
    end

    step("judge",
      action: CallModel,
      params: %{
        model: "lab:judge",
        question: input(:question),
        members: result("members"),
        cap: input(:cap)
      }
    )

    output(%{members: result("members"), judge: result("judge")})
  end
end

defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Benchmark do
  use Jido.Agent, name: "lab_model_council_benchmark"

  alias Jido.Lab.EveTemplates.EveLlmCouncilTemplate.{CallModel, Council}

  routes do
    signal_source("/lab/model-council")

    route "lab.model_council.council", Council, as: :council do
      state(:unchanged)
      reply("lab.model_council.council.result", from: output())
    end

    route "lab.model_council.single", CallModel, as: :single, defaults: %{model: "lab:single"} do
      state(:unchanged)
      reply("lab.model_council.single.result", from: output())
    end
  end
end
