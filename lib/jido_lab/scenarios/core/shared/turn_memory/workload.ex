defmodule Jido.Lab.TurnMemory.ReadFile do
  use Jido.Action,
    name: "read_file",
    description: "Read one synthetic incident log",
    schema: Jido.Joi.object(%{path: Jido.Joi.string()}),
    output_schema: Jido.Joi.object(%{text: Jido.Joi.string()})

  @impl true
  def run(%{path: path}, _context) do
    line = "#{path}: 503 from upstream, connection pool at capacity\n"
    {:ok, %{text: String.duplicate(line, 10)}}
  end
end

defmodule Jido.Lab.TurnMemory.IncidentAgent do
  use Jido.AI.Agent,
    name: "lab_turn_memory_incident",
    description: "Analyze synthetic incident logs with a scripted model"

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_calls(7)
        tool_rounds(2)
        model_calls(3)
        retries(0)
        elapsed_ms(10_000)
      end
    end

    tools do
      action(Jido.Lab.TurnMemory.ReadFile)
    end
  end
end

defmodule Jido.Lab.TurnMemory.OfflineClient do
  @behaviour Jido.AI.InferenceClient

  alias Jido.Lab.TurnMemory
  alias ReqLLM.{Context, Response, ToolCall}

  @impl true
  def generate_text(model, context, _options) do
    {recent, [%{content: [%{text: input}]} | _]} =
      context
      |> Context.to_list()
      |> Enum.reverse()
      |> Enum.split_while(&(&1.role != :user))

    round = Enum.count(recent, &(&1.role == :assistant and (&1.tool_calls || []) != []))

    with :ok <- wait_for_disconnect(input, round) do
      {reason, message} = answer(input, round)

      {:ok,
       %Response{
         id: "offline-#{round}",
         model: model,
         context: context,
         finish_reason: reason,
         message: message
       }}
    end
  end

  defp answer(input, round) when round in [0, 1] do
    request = :crypto.hash(:sha256, input) |> Base.encode16(case: :lower) |> binary_part(0, 16)

    calls =
      for file <- 1..(4 - round) do
        id = "#{request}-#{round}-#{file}"
        path = "log-#{round}-#{file}.txt"
        ToolCall.new(id, "read_file", Jason.encode!(%{path: path}))
      end

    {:tool_calls, Context.assistant("", tool_calls: calls)}
  end

  defp answer(_input, _round),
    do: {:stop, Context.assistant("The upstream connection pool is at capacity.")}

  defp wait_for_disconnect("lab-recovery " <> data, 0) do
    [turn_id, _label] = String.split(data, " ", parts: 2)

    Phoenix.PubSub.broadcast(
      Jido.Lab.PubSub,
      TurnMemory.reply_topic(turn_id),
      {:turn_memory_model_waiting, turn_id, self()}
    )

    receive do
      {:turn_memory_continue, ^turn_id} -> :ok
    after
      5_000 -> {:error, :caller_disconnect_timed_out}
    end
  end

  defp wait_for_disconnect(_input, _round), do: :ok

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
