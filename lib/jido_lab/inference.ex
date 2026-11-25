defmodule Jido.Lab.Inference do
  @moduledoc "Runs scenario prompts with the model selected in Lab Settings."

  alias Jido.Lab.Inference.Settings

  def label(%{"mode" => "offline"}), do: "Offline commands"
  def label(%{"enabled" => false}), do: "Offline commands"
  def label(%{"mode" => "lmstudio", "model" => model}), do: "LM Studio · #{model}"
  def label(%{"mode" => "hosted", "model" => model}), do: model

  @doc "Calls ReqLLM.generate_text/3 with the active model, or returns `{:error, :offline}`."
  @spec generate_text(ReqLLM.Context.prompt(), keyword()) ::
          {:ok, ReqLLM.Response.t()} | {:error, term()}
  def generate_text(prompt, opts \\ []) do
    request(Settings.current(), prompt, opts, &ReqLLM.generate_text/3)
  end

  @doc "Calls ReqLLM.stream_text/3 with the active model, or returns `{:error, :offline}`."
  @spec stream_text(ReqLLM.Context.prompt(), keyword()) ::
          {:ok, ReqLLM.StreamResponse.t()} | {:error, term()}
  def stream_text(prompt, opts \\ []) do
    request(Settings.current(), prompt, opts, &ReqLLM.stream_text/3)
  end

  @doc "Returns the selected model and request options for one Jido AI turn."
  def agent_options(opts) do
    selection = Settings.current()

    if Settings.enabled?(selection) do
      %{"mode" => mode, "model" => model} = selection
      spec = if mode == "lmstudio", do: "lmstudio:" <> model, else: model
      {:ok, spec, Keyword.merge(options(mode), opts)}
    else
      {:error, :offline}
    end
  end

  @doc false
  def probe(selection) do
    result =
      request(
        Map.delete(selection, "enabled"),
        "Reply with the single word Ready.",
        [],
        &ReqLLM.generate_text/3
      )

    case reply_text(result) do
      {:error, :offline} -> {:error, "Choose an inference provider first."}
      result -> result
    end
  end

  @doc false
  def reply_text({:ok, response}) do
    with text when is_binary(text) <- ReqLLM.Response.text(response),
         trimmed when trimmed != "" <- String.trim(text) do
      {:ok, trimmed}
    else
      _ -> {:error, "The model returned no text."}
    end
  end

  def reply_text({:error, :offline} = result), do: result
  def reply_text({:error, reason}), do: {:error, error_message(reason)}

  defp request(%{"mode" => "offline"}, _prompt, _opts, _generate), do: {:error, :offline}
  defp request(%{"enabled" => false}, _prompt, _opts, _generate), do: {:error, :offline}

  defp request(%{"mode" => mode, "model" => model}, prompt, opts, generate) do
    with {:ok, spec} <- Settings.model_spec(mode, model) do
      generate.(spec, prompt, Keyword.merge(options(mode), opts))
    end
  end

  defp options(mode) do
    opts = [max_tokens: 512, receive_timeout: 60_000, max_retries: 0]
    if mode == "lmstudio", do: [reasoning_effort: :none] ++ opts, else: opts
  end

  defp error_message(%ReqLLM.Error.API.Request{status: status})
       when status in [401, 403],
       do: "The provider rejected authentication. Check the API key in .env and restart Jido Lab."

  defp error_message(%ReqLLM.Error.API.Request{status: 429}),
    do: "The provider reached its request or usage limit."

  defp error_message(_reason),
    do:
      "The model did not complete the request. Check the model ID, provider connection, and API key."
end
