defmodule Jido.Lab.EveTemplates.SanityCopilotEveTemplate.Reviewer do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, %{"required" => ["draft", "schema"]}, _options) do
    [%{role: :system}, %{role: :user, content: [%{text: json}]}] = Context.to_list(context)

    %{
      "draft" => %{"revision" => revision, "source_revision" => source, "claimed_limit" => claim},
      "evidence" => %{"limit" => limit},
      "schema" => %{"required_in_production" => required}
    } = Jason.decode!(json)

    object = %{
      "draft" => %{
        "decision" => if(claim == limit, do: "approve", else: "decline"),
        "revision" => revision,
        "source_revision" => source
      },
      "schema" => if(required, do: "decline", else: "approve")
    }

    {:ok,
     %Response{
       id: "lab-sanity-review",
       model: model,
       context: context,
       finish_reason: :stop,
       message: Context.assistant(Jason.encode!(object)),
       object: object
     }}
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
