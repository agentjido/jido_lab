defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Fixture do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @kits "A kit has 7 parts. How many parts are in 6 kits?"
  @tank "A tank holds 80 liters. After 25 liters drain, how many remain?"

  def questions, do: [{:kits, @kits}, {:tank, @tank}]

  @impl true
  def generate_text(model, context, _options) do
    [%{content: [%{text: prompt}]}] = Context.to_list(context)
    %{"question" => question, "candidates" => candidates} = Jason.decode!(prompt)
    {answer, cost} = answer(model, question, candidates)

    {:ok,
     %Response{
       id: model,
       model: model,
       context: context,
       finish_reason: :stop,
       message: Context.assistant(answer),
       usage: %{total_cost: cost}
     }}
  end

  defp answer("lab:single", @kits, []), do: {"42", 0.001}
  defp answer("lab:single", @tank, []), do: {"55", 0.001}
  defp answer("lab:d", @kits, []), do: {"41", 0.0002}
  defp answer("lab:d", @tank, []), do: {"55", 0.0002}
  defp answer(model, @kits, []) when model in ~w(lab:a lab:b lab:c), do: {"42", 0.0002}
  defp answer(model, @tank, []) when model in ~w(lab:a lab:b lab:c), do: {"65", 0.0002}

  defp answer("lab:judge", _question, [_, _, _, _] = candidates) do
    {answer, _votes} =
      candidates |> Enum.frequencies() |> Enum.max_by(fn {answer, n} -> {n, answer} end)

    {answer, 0.0002}
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end

defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Grader do
  @answers %{kits: "42", tank: "55"}

  def reference(id), do: Map.fetch!(@answers, id)
  def correct?(id, answer), do: String.trim(answer) == reference(id)
end
