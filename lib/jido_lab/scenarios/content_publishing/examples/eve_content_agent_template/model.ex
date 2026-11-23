defmodule Jido.Lab.EveTemplates.EveContentAgentTemplate.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, %{"required" => ["body", "source_id"]}, options) do
    [%{role: :system}, %{role: :user, content: [%{text: json}]}] = Context.to_list(context)
    %{"id" => source, "hours" => hours} = Jason.decode!(json)

    body =
      case options[:mode] do
        :bad_style -> "Keep export links open for #{hours} hours with seamless access."
        :bad_claim -> "Keep export links open for #{hours + 1} hours."
        :default -> "Keep export links open for #{hours} hours."
      end

    object = %{"body" => body, "source_id" => source}

    {:ok,
     %Response{
       id: "lab-release-notes",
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
