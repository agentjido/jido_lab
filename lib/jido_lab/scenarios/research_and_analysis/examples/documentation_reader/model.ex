defmodule Jido.Lab.DocumentationReader.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @impl true
  def generate_object(model, context, schema, opts) do
    with [%{role: :user, content: [%{text: input}]}] <- Context.to_list(context),
         %{"required" => ["tool", "arguments", "source"]} <- schema,
         {:ok, %{"question" => question, "guide" => guide}} <- Jason.decode(input),
         {:ok, tool, arguments} <- choose(question),
         {:ok, source} <- source(guide, tool) do
      plan = %{"tool" => tool, "arguments" => arguments, "source" => source}
      plan = alter(plan, Keyword.fetch!(opts, :mode))

      {:ok,
       %Response{
         id: "lab-documentation-plan",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(plan)),
         object: plan
       }}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_documentation_prompt}
    end
  end

  defp choose("Find one document about cartridges."),
    do: {:ok, "search", %{"query" => "cartridges", "limit" => 1}}

  defp choose("Open the search result with ID lore.context-and-requirements."),
    do: {:ok, "read", %{"id" => "lore.context-and-requirements"}}

  defp choose("Find lore pages that link to hateoas."),
    do: {:ok, "backlinks", %{"slug" => "hateoas"}}

  defp choose("Find the direct neighbors of durability."),
    do: {:ok, "neighbors", %{"slug" => "durability", "depth" => 1}}

  defp choose("Connect cartridges to hexagonal-architecture."),
    do: {:ok, "path", %{"from" => "cartridges", "to" => "hexagonal-architecture"}}

  defp choose(_question), do: {:error, :unknown_question}

  defp source(guide, tool) do
    entry = Enum.find(String.split(guide, "\n- "), &String.starts_with?(&1, "`#{tool}` "))

    case Regex.run(~r/\]\((https:\/\/[^)]+)\)/, entry || "", capture: :all_but_first) do
      [source] -> {:ok, source}
      _ -> {:error, :missing_tool_in_guide}
    end
  end

  defp alter(plan, :reference), do: plan
  defp alter(plan, :wrong_tool), do: %{plan | "tool" => "mentions"}
  defp alter(plan, :wrong_arguments), do: %{plan | "arguments" => %{"slug" => "durability"}}
  defp alter(plan, :wrong_source), do: %{plan | "source" => "https://ratstack.sh/news"}

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
