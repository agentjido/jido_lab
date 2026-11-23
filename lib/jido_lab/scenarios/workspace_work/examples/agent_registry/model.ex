defmodule Jido.Lab.AgentRegistry.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response, ToolCall}

  @impl true
  def generate_text(model, messages, options) do
    {round, [request | _earlier]} =
      messages
      |> Context.to_list()
      |> Enum.reverse()
      |> Enum.split_while(&(&1.role != :user))

    with ["read_agent_guide"] <- Enum.map(Keyword.fetch!(options, :tools), & &1.name),
         {:ok, finish, message} <- respond(request, round) do
      {:ok,
       %Response{
         id: "lab-registry-fixture",
         model: model,
         context: messages,
         finish_reason: finish,
         message: message
       }}
    else
      other -> {:error, {:unexpected_registry_model_request, other}}
    end
  end

  defp respond(%{content: [%{text: "Read the installed guide."}]}, []),
    do: call("read_agent_guide")

  defp respond(%{content: [%{text: "Write a report draft."}]}, []), do: call("write_draft")

  defp respond(_request, [%{role: :tool, metadata: %{tool_output: %{"guide" => guide}}} | _turn]),
    do: {:ok, :stop, Context.assistant(guide)}

  defp respond(request, round), do: {:error, {:unexpected_registry_round, request, round}}

  defp call(name) do
    tool = ToolCall.new("registry-#{name}", name, "{}")
    {:ok, :tool_calls, Context.assistant("", tool_calls: [tool])}
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
