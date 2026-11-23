defmodule Jido.Lab.BrowserFormAndVisualQA.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, schema, _opts) do
    with [%{role: :user, content: [%{text: prompt}]}] <- Context.to_list(context),
         %{"required" => ["name", "email", "priority"]} <- schema,
         {:ok, fields} <- read_request(prompt) do
      {:ok,
       %Response{
         id: "lab-service-request-fields",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(fields)),
         object: fields
       }}
    end
  end

  defp read_request("Send an urgent request for Avery North with email avery@example.test.") do
    {:ok, %{"name" => "Avery North", "email" => "avery@example.test", "priority" => "urgent"}}
  end

  defp read_request("Send an urgent request for Avery North. The email address is missing.") do
    {:ok, %{"name" => "Avery North", "email" => nil, "priority" => "urgent"}}
  end

  defp read_request(_), do: {:error, :unknown_form_request}

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
