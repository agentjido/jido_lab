defmodule Jido.Lab.PhoneHandoff do
  use Jido.Lab.Scenario, sources: ["../../agent.ex"]

  alias Jido.AgentServer
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias __MODULE__.Relay
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  @setup %{"type" => "setup", "callSid" => "fixture-call-64"}
  @interrupt %{
    "type" => "interrupt",
    "utteranceUntilInterrupt" => "I can check your order",
    "durationUntilInterruptMs" => 640
  }
  @request %{
    "type" => "prompt",
    "voicePrompt" => "Please connect me to a person.",
    "last" => true
  }

  @impl true
  def definition do
    %{
      id: "phone-handoff",
      primary_agent: %{
        module: Jido.Lab.SupportDesk.CustomerAgent,
        file: "agent.ex",
        focus: ~s(route "lab.phone.frame")
      },
      summary:
        "Keep the words heard before a caller interrupts and request one operator handoff.",
      packages: ~w(jido),
      fixture: "Conversation Relay JSON fixture and scripted model review",
      follow_up_to: "eve-voice-template",
      source_url: "https://github.com/vercel/eve/discussions/4249"
    }
  end

  @impl true
  def steps, do: [{"Interrupt playback and request an operator", &prove/1}]

  def fixture_frames do
    [@setup, @interrupt, Map.put(@request, "last", false), @request, @request]
  end

  def exercise(frames \\ fixture_frames()) do
    Runtime.with_agent(Agent, fn agent ->
      with {:ok, replies} <- deliver(agent, frames) do
        %{agent: %{state: state}} = AgentServer.snapshot(agent)

        {:ok,
         %{
           call_id: state.call_id,
           phase: state.phase,
           transcript: state.transcript,
           replies: replies
         }}
      end
    end)
  end

  defp deliver(agent, frames) do
    Enum.reduce_while(frames, {:ok, []}, fn frame, {:ok, replies} ->
      case Relay.exchange(agent, Jason.encode!(frame)) do
        {:ok, nil} -> {:cont, {:ok, [nil | replies]}}
        {:ok, reply} -> {:cont, {:ok, [Jason.decode!(reply) | replies]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, replies} -> {:ok, Enum.reverse(replies)}
      error -> error
    end
  end

  defp prove(state) do
    with {:ok,
          %{
            phase: "handoff",
            transcript: [heard, request],
            replies: [
              %{"type" => "text"},
              nil,
              nil,
              %{"type" => "end", "handoffData" => data},
              nil
            ]
          } = evidence} <- exercise(),
         {:ok, %{"reasonCode" => "operator-requested", "callRef" => call}} <- Jason.decode(data),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the heard words, the final caller request, and the single end frame.",
             evidence,
             "The transcript contains the spoken prefix and final request. One end frame requests an operator."
           ) do
      {:ok, state,
       [
         {"Assistant words heard", heard.text},
         {"Playback interrupted at", "#{heard.interrupted_after_ms} ms"},
         {"Final caller prompt", request.text},
         {"Handoff frames", "1 for #{call}"},
         {"Handoff reason", "operator-requested"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_phone_evidence, other}}
    end
  end
end
