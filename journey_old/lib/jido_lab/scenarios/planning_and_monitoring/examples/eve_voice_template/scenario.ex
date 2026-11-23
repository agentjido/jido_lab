defmodule Jido.Lab.EveTemplates.EveVoiceTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../reminder.ex"]

  alias Jido.Lab.DurableGoalsCoach.Agent

  alias Jido.AgentServer
  alias Jido.Lab.Runtime
  alias Jido.Lab.EveTemplates.EveVoiceTemplate.{Model, Scheduler, VoiceSession}
  alias Jido.Plugin.Timer

  @now ~U[2026-11-23 13:00:00Z]
  @due ~U[2026-11-23 13:05:00Z]
  @session "fixture-call-1"

  @impl true
  def definition do
    %{
      id: "eve-voice-template",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.voice.transcript")},
      summary: "Schedule one reminder after the user approves it in a voice session.",
      packages: ~w(jido),
      fixture: "Scripted voice model, transcript source, and a local Timer clock",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/eve-voice-template"
    }
  end

  @impl true
  def steps, do: [{"Check speaker identity, replay approval, and advance the clock", &prove/1}]

  def exercise do
    Scheduler.with_clock(@now, fn id ->
      Runtime.with_agent(Agent, &run_session(&1, id),
        id: id,
        plugin_runtime_options: [{Timer, delivery_adapter: Scheduler}]
      )
    end)
  end

  defp run_session(agent, id) do
    with {:ok, request} <- VoiceSession.microphone(@session, Model.clip(:request)),
         :ok <- turn(agent, request),
         %{reminder: %{prompt: prompt}, schedules: 0} = proposed <- checkpoint(agent, id),
         {:ok, output} <- VoiceSession.playback(@session, prompt),
         :ok <- turn(agent, output),
         {:ok, assistant} <- VoiceSession.playback(@session, "approve"),
         :ok <- turn(agent, assistant),
         echoed = checkpoint(agent, id),
         {:ok, foreign} <- VoiceSession.microphone("fixture-call-2", Model.clip(:approval)),
         :ok <- turn(agent, foreign),
         foreign_result = checkpoint(agent, id),
         {:ok, interim} <- VoiceSession.microphone(@session, Model.clip(:approval), final: false),
         :ok <- turn(agent, interim),
         interim_result = checkpoint(agent, id),
         {:ok, approval} <- VoiceSession.microphone(@session, Model.clip(:approval)),
         :ok <- turn(agent, approval, :pending),
         :ok <- Scheduler.await_schedule(id),
         authorized = checkpoint(agent, id),
         :ok <- turn(agent, approval),
         replayed = checkpoint(agent, id),
         :ok <- Scheduler.advance(id, agent, DateTime.add(@due, -1, :millisecond)),
         early = checkpoint(agent, id),
         :ok <- Scheduler.advance(id, agent, @due),
         due = checkpoint(agent, id),
         :ok <- Scheduler.advance(id, agent, @due) do
      {:ok,
       %{
         prompt: output.signal.data.text,
         assistant_text: assistant.signal.data.text,
         user_text: approval.signal.data.text,
         proposed: proposed,
         echoed: echoed,
         foreign: foreign_result,
         interim: interim_result,
         authorized: authorized,
         replayed: replayed,
         early: early,
         due: due,
         final: checkpoint(agent, id),
         timer: Scheduler.snapshot(id)
       }}
    else
      {:error, _} = error -> error
      other -> {:error, {:unexpected_voice_session, other}}
    end
  end

  defp turn(agent, event, effects \\ :none) do
    context = %{voice: event.voice, now: @now, jido_ai_inference_client: Model}

    case AgentServer.call(agent, event.signal, context: context) do
      {:ok, %{status: :committed, effects: ^effects}} -> :ok
      other -> {:error, {:unexpected_voice_turn, other}}
    end
  end

  defp checkpoint(agent, id) do
    %{agent: %{state: %{reminder: reminder}}} = AgentServer.snapshot(agent)
    timer = Scheduler.snapshot(id)

    %{
      reminder: reminder,
      schedules: length(timer.attempts),
      deliveries: length(timer.deliveries)
    }
  end

  defp prove(state) do
    with {:ok, proof} <- exercise(),
         %{reminder: %{status: :pending}, schedules: 0} <- proof.echoed,
         %{reminder: %{status: :pending}, schedules: 0} <- proof.foreign,
         %{reminder: %{status: :pending}, schedules: 0} <- proof.interim,
         %{reminder: %{status: :scheduled}, schedules: 1} <- proof.replayed,
         %{reminder: %{status: :delivered}, schedules: 1, deliveries: 1} <- proof.final,
         [%{due_at: due_at}] <- proof.timer.attempts,
         :eq <- DateTime.compare(@due, due_at) do
      {:ok, state,
       [
         {"Spoken prompt", proof.prompt},
         {"After assistant said “approve”", "Pending. No reminder scheduled."},
         {"After another session and partial transcript", "Pending. No reminder scheduled."},
         {"Reminders scheduled after user approval and replay", proof.replayed.schedules},
         {"Reminder title", proof.final.reminder.title},
         {"Scheduled time", DateTime.to_iso8601(due_at)},
         {"Deliveries before the due time", proof.early.deliveries},
         {"Deliveries at the due time", proof.final.deliveries}
       ]}
    else
      {:error, _} = error -> error
      other -> {:error, {:unexpected_reminder_evidence, other}}
    end
  end
end
