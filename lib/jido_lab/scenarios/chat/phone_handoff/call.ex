defmodule Jido.Lab.PhoneHandoff.Call do
  use Jido.Agent, name: "lab_phone_handoff"

  @greeting "I can check your order and explain our delivery options."
  @handoff_request "Please connect me to a person."

  state do
    schema(
      Jido.Joi.object(%{
        call_id: Jido.Joi.string() |> Jido.Joi.default(""),
        phase: Jido.Joi.string() |> Jido.Joi.default("waiting"),
        transcript: Jido.Joi.list(Jido.Joi.map()) |> Jido.Joi.default([])
      })
    )
  end

  routes do
    signal_source("/lab/phone-handoff")

    route "lab.phone.frame", as: :relay_frame do
      action %{frame: frame},
        schema: Jido.Joi.object(%{frame: Jido.Joi.map()}),
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}),
        context: context do
        handle(frame, context.agent_state)
      end

      state(from: output(:state))
      reply("lab.phone.frame_processed", from: output(:reply))
    end
  end

  defp handle(%{"type" => "setup", "callSid" => id}, %{phase: "waiting"} = state)
       when is_binary(id) and byte_size(id) > 0 do
    frame = %{"type" => "text", "token" => @greeting, "last" => true, "interruptible" => true}
    result(%{state | call_id: id, phase: "playing"}, frame)
  end

  defp handle(
         %{
           "type" => "interrupt",
           "utteranceUntilInterrupt" => heard,
           "durationUntilInterruptMs" => elapsed
         },
         %{phase: "playing"} = state
       )
       when is_binary(heard) and is_integer(elapsed) and elapsed >= 0 do
    if String.starts_with?(@greeting, heard) do
      utterance = %{speaker: "assistant", text: heard, interrupted_after_ms: elapsed}
      result(%{state | transcript: [utterance], phase: "listening"})
    else
      {:error, :unknown_playback}
    end
  end

  defp handle(
         %{"type" => "prompt", "last" => true, "voicePrompt" => text},
         %{phase: "listening"} = state
       )
       when is_binary(text) do
    utterance = %{speaker: "caller", text: text}
    state = %{state | transcript: state.transcript ++ [utterance]}

    if text == @handoff_request do
      data = Jason.encode!(%{reasonCode: "operator-requested", callRef: state.call_id})
      result(%{state | phase: "handoff"}, %{"type" => "end", "handoffData" => data})
    else
      result(state)
    end
  end

  defp handle(_frame, state), do: result(state)

  defp result(state, frame \\ nil), do: {:ok, %{state: state, reply: %{frame: frame}}}
end
