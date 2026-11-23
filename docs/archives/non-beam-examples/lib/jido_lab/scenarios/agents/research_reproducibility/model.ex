defmodule Jido.Lab.ResearchReproducibility.Model do
  @behaviour Jido.AI.InferenceClient

  alias Jido.Lab.ResearchReproducibility.Notebook
  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, schema, opts) do
    mode = Keyword.fetch!(opts, :mode)

    with [%{role: :user, content: [%{text: input}]}] <- Context.to_list(context),
         {:ok, request} <- Jason.decode(input),
         {:ok, result} <- reply(request, schema["required"], mode) do
      {:ok,
       %Response{
         id: "lab-research-output",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(result)),
         object: result
       }}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_research_prompt}
    end
  end

  defp reply(
         %{
           "questions" => %{"sample_size" => _, "scope" => _, "wait_reduction" => _},
           "passages" => passages
         },
         ["claims"],
         mode
       ) do
    if Enum.all?(~w(P01 P02 P03 P04), &String.contains?(passages, "## #{&1} ")) do
      reduction = %{"id" => "wait_reduction", "value" => 6, "citations" => ["P02", "P03"]}

      claims = [
        %{"id" => "sample_size", "value" => 8, "citations" => ["P01"]},
        alter_claim(reduction, mode),
        %{"id" => "scope", "value" => "weekday mornings only", "citations" => ["P04"]}
      ]

      {:ok, %{"claims" => claims}}
    else
      {:error, :missing_passages}
    end
  end

  defp reply(%{"instruction" => _, "observations" => [_ | _]}, ["script"], :reference),
    do: {:ok, %{"script" => Notebook.script()}}

  defp reply(%{"instruction" => _}, ["script"], :unexpected_script),
    do: {:ok, %{"script" => "// Missing the requested figure."}}

  defp reply(_request, _fields, _mode), do: {:error, :unknown_research_task}

  defp alter_claim(claim, :reference), do: claim
  defp alter_claim(claim, :wrong_citation), do: %{claim | "citations" => ["P01", "P03"]}
  defp alter_claim(claim, :wrong_value), do: %{claim | "value" => 9}

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
