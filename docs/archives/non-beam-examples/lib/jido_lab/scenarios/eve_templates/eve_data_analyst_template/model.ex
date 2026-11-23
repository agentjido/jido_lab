defmodule Jido.Lab.EveTemplates.EveDataAnalystTemplate.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, schema, opts) do
    with [%{role: :user, content: [%{text: text}]}] <- Context.to_list(context),
         %{"required" => ["points", "change_cents", "changes"]} <- schema,
         {:ok, %{"points" => points, "changes" => changes}} <- Jason.decode(text) do
      net = Enum.sum_by(changes, & &1["cents"])

      object =
        %{"points" => points, "change_cents" => net, "changes" => changes}
        |> alter(opts[:fixture])

      {:ok,
       %Response{
         id: "lab-revenue-explanation",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(object)),
         object: object
       }}
    else
      _ -> {:error, :unexpected_revenue_request}
    end
  end

  defp alter(object, :wrong_label),
    do: put_in(object, ["points", Access.at(0), "period"], "2025-02")

  defp alter(object, :wrong_change), do: Map.update!(object, "change_cents", &(-&1))
  defp alter(object, _), do: object

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
