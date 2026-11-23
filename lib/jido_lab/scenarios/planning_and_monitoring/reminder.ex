defmodule Jido.Lab.Journeys.PlanningAndMonitoring.Reminder do
  alias Jido.AI.InferenceClient.Selection
  alias Jido.Plugin.Timer
  alias ReqLLM.{Context, Response}

  @proposal_schema %{
    "type" => "object",
    "required" => ["title", "due_at"],
    "properties" => %{
      "title" => %{"type" => "string"},
      "due_at" => %{"type" => "string", "format" => "date-time"}
    }
  }
  @approval_prompt "Say approve to schedule the reminder."

  alias Jido.Lab.DurableGoalsCoach.Agent

  def hear(
        %{
          agent_state: %{reminder: %{status: :pending, session: session} = reminder} = state,
          voice: %{source: :microphone, session: session},
          now: now
        },
        %{text: "approve", final: true}
      ) do
    delay = DateTime.diff(reminder.due_at, now, :millisecond)

    if delay >= 0 do
      signal = Agent.due_signal!(Map.take(reminder, [:id, :title, :due_at]))

      {:ok, %{state | reminder: %{reminder | status: :scheduled}},
       [Timer.schedule(delay, signal)]}
    else
      {:error, Jido.Error.execution_error("The reminder time has passed")}
    end
  end

  def hear(
        %{
          agent_state: %{reminder: empty} = state,
          voice: %{source: :microphone, session: session}
        } = context,
        %{text: request, final: true}
      )
      when map_size(empty) == 0 do
    client = Selection.client!(context)
    prompt = Context.new([Context.user(request)])

    with {:ok, response} <- client.generate_object("lab:reminder", prompt, @proposal_schema, []),
         %{"title" => title, "due_at" => due_at} when is_binary(title) and is_binary(due_at) <-
           Response.object(response),
         {:ok, due_at, 0} <- DateTime.from_iso8601(due_at) do
      reminder = %{
        id: Jido.Id.uuid7(),
        session: session,
        status: :pending,
        title: title,
        due_at: due_at,
        prompt: @approval_prompt
      }

      {:ok, %{state | reminder: reminder}}
    else
      _ -> {:error, Jido.Error.execution_error("The model did not return a reminder")}
    end
  end

  def hear(%{agent_state: state}, _transcript), do: {:ok, state}

  def deliver(%{reminder: %{status: :scheduled, id: id} = reminder} = state, %{id: id}) do
    {:ok, %{state | reminder: %{reminder | status: :delivered}}}
  end

  def deliver(state, _data), do: {:ok, state}
end
