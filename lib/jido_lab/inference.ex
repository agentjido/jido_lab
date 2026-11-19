defmodule JidoLab.Inference do
  @moduledoc "Shared ReqLLM text generation for interactive scenarios."

  alias JidoLab.Inference.Settings

  def label(%{"mode" => "offline"}), do: "Offline commands"
  def label(%{"mode" => "lmstudio", "model" => model}), do: "LM Studio · #{model}"
  def label(%{"mode" => "hosted", "model" => model}), do: model

  @doc "Returns the selected model and request options for one Jido AI turn."
  def agent_options(opts) do
    case Settings.current() do
      %{"mode" => "offline"} ->
        {:error, :offline}

      %{"mode" => mode, "model" => model} ->
        spec = if mode == "lmstudio", do: "lmstudio:" <> model, else: model
        {:ok, spec, Keyword.merge(options(mode), opts)}
    end
  end

  def text(%{"mode" => "offline"}, _context), do: {:error, "Choose an inference provider first."}

  def text(%{"mode" => mode, "model" => model}, context) do
    with {:ok, spec} <- Settings.model_spec(mode, model),
         {:ok, response} <- ReqLLM.generate_text(spec, context, options(mode)),
         text when is_binary(text) <- ReqLLM.Response.text(response),
         trimmed when trimmed != "" <- String.trim(text) do
      {:ok, trimmed}
    else
      {:error, reason} -> {:error, error_message(reason, mode)}
      _ -> {:error, "The model returned no text."}
    end
  end

  defp options(mode) do
    opts = [max_tokens: 512, receive_timeout: 60_000, max_retries: 0]
    if mode == "lmstudio", do: [reasoning_effort: :none] ++ opts, else: opts
  end

  defp error_message(%ReqLLM.Error.API.Request{status: status}, _mode)
       when status in [401, 403],
       do: "The provider rejected authentication. Check the API key in .env and restart Jido Lab."

  defp error_message(%ReqLLM.Error.API.Request{status: 429}, _mode),
    do: "The provider reached its request or usage limit."

  defp error_message(_reason, "lmstudio"),
    do:
      "LM Studio did not complete the request. Check its server, model ID, and optional API token."

  defp error_message(_reason, _mode),
    do: "ReqLLM could not complete the request. Check the provider, model ID, and API key."
end
