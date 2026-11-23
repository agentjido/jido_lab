defmodule Jido.Lab.EveTemplates.EveVoiceTemplate.VoiceSession do
  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.DurableGoalsCoach.Agent
  alias Jido.Lab.EveTemplates.EveVoiceTemplate.Model

  def microphone(session, audio, opts \\ []) do
    transcribe(session, :microphone, audio, Keyword.get(opts, :final, true))
  end

  def playback(session, line) do
    client = Selection.client!(%{jido_ai_inference_client: Model})

    with {:ok, %{audio: audio}} <- client.speak("lab:voice", line, []) do
      transcribe(session, :playback, audio, true)
    end
  end

  defp transcribe(session, source, audio, final?) do
    client = Selection.client!(%{jido_ai_inference_client: Model})

    with {:ok, %{text: text}} <- client.transcribe("lab:voice", audio, []) do
      signal = Agent.transcript_signal!(%{text: text, final: final?})
      {:ok, %{signal: signal, voice: %{session: session, source: source}}}
    end
  end
end
