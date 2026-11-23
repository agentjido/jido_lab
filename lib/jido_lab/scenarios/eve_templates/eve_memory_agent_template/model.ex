defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplate.Model do
  @behaviour Jido.AI.InferenceClient

  alias Jido.Lab.EveTemplates.EveMemoryAgentTemplate.Fixture
  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, %{"required" => ["preference"]}, opts) do
    key = Keyword.fetch!(opts, :journal)
    mode = Keyword.fetch!(opts, :mode)

    with [
           %{role: :system, content: [%{text: system}]},
           %{role: :user, content: [%{text: text}]}
         ] <- Context.to_list(context),
         {:ok, %{"question" => _, "preference" => preference} = input} <- Jason.decode(text),
         :ok <- Fixture.record(key, {:prompt, %{system: system, input: input}}) do
      answer = %{"preference" => recall(mode, preference)}

      {:ok,
       %Response{
         id: "lab-preference-recall",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(answer)),
         object: answer
       }}
    else
      _ -> {:error, :invalid_recall_prompt}
    end
  end

  defp recall(:recall, preference), do: preference
  defp recall(:omit, _preference), do: nil

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
