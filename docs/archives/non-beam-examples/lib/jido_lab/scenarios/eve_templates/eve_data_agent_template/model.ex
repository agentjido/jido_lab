defmodule Jido.Lab.EveTemplates.EveDataAgentTemplate.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, schema, opts) do
    with [%{role: :user, content: [%{text: text}]}] <- Context.to_list(context),
         %{"required" => ["queries"]} <- schema,
         {:ok, %{"documentation" => docs, "questions" => questions}} <- Jason.decode(text),
         true <- Enum.all?(~w(dim_customers fct_orders fct_payments), &String.contains?(docs, &1)) do
      queries =
        for %{"id" => id} <- questions, do: %{"id" => id, "metric" => metric(id, opts[:fixture])}

      object = %{"queries" => queries}

      {:ok,
       %Response{
         id: "lab-dbt-queries",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(object)),
         object: object
       }}
    else
      _ -> {:error, :invalid_model_documentation}
    end
  end

  defp metric("C01", :with_mismatches), do: "O01"
  defp metric("P05", :with_mismatches), do: "P02"
  defp metric("P06", :unknown_metric), do: "unsupported"
  defp metric(id, _mode), do: id

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
