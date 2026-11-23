defmodule Jido.Lab.EveTemplates.EveVoiceTemplate.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}
  alias ReqLLM.Speech.Result, as: Speech
  alias ReqLLM.Transcription.Result, as: Transcript

  @request "Remind me to call Casey on November 23 at 13:05 UTC."
  @prompt "Say approve to schedule the reminder."
  @request_pcm <<1::little-16, 2::little-16>>
  @prompt_pcm <<3::little-16, 4::little-16>>
  @approval_pcm <<5::little-16, 6::little-16>>

  def clip(:request), do: @request_pcm
  def clip(:approval), do: @approval_pcm

  @impl true
  def transcribe(_model, @request_pcm, []), do: transcript(@request)
  def transcribe(_model, @prompt_pcm, []), do: transcript(@prompt)
  def transcribe(_model, @approval_pcm, []), do: transcript("approve")
  def transcribe(_model, _audio, _opts), do: {:error, :unknown_voice_clip}

  @impl true
  def speak(_model, @prompt, []), do: speech(@prompt_pcm)
  def speak(_model, "approve", []), do: speech(@approval_pcm)
  def speak(_model, _text, _opts), do: {:error, :unknown_voice_line}

  @impl true
  def generate_object(model, context, %{"required" => ["title", "due_at"]}, []) do
    case Context.to_list(context) do
      [%{role: :user, content: [%{text: @request}]}] ->
        result = %{"title" => "Call Casey", "due_at" => "2026-11-23T13:05:00Z"}

        {:ok,
         %Response{
           id: "lab-voice-reminder",
           model: model,
           context: context,
           finish_reason: :stop,
           message: Context.assistant(Jason.encode!(result)),
           object: result
         }}

      _ ->
        {:error, :unknown_reminder_request}
    end
  end

  defp transcript(text), do: {:ok, %Transcript{text: text, language: "en"}}

  defp speech(audio), do: {:ok, %Speech{audio: audio, media_type: "audio/pcm", format: "pcm"}}

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name not in [:generate_object, :speak, :transcribe] do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
