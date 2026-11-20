defmodule JidoLab.Scenarios.RequestReply do
  use JidoLab.Scenario, sources: ["../agent_runtime.ex"]

  alias Jido.{AgentServer, Signal}
  alias JidoLab.AgentRuntime

  defmodule Worker do
    use Jido.Agent, name: "lab_request_reply_worker"

    routes do
      signal_source("/jido-lab/round-trip")

      route "lab.round_trip.request", as: :request do
        action input,
          schema: Jido.Joi.object(%{request_id: Jido.Joi.string(), message: Jido.Joi.string()}),
          output_schema: Jido.Joi.object(%{reply: Jido.Joi.map(), state: Jido.Joi.map()}) do
          {:ok, %{reply: input, state: %{}}}
        end

        state(from: output(:state))
        reply("lab.round_trip.reply", from: output(:reply))
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "lab-request-reply",
      packages: ~w(jido jido_signal),
      chapter: "Core",
      group: "Signal delivery",
      title: "Correlate a worker reply",
      description:
        "Send a request to a Jido worker and verify that the reply carries the same ID.",
      guide: """
      This runnable version takes the request and reply check from the archived lab's
      topology and shows it with one live worker. Compare it with the **Request and
      reply topology** source entry for the earlier bus and worker group.
      """,
      fields: [%{id: "message", label: "Request message", default: "Check the order"}]
    }
  end

  @impl true
  def setup(%{"message" => message}) do
    id = "request-#{System.unique_integer([:positive])}"
    {:ok, %{request: Worker.request_signal!(%{request_id: id, message: message}), reply: nil}}
  end

  @impl true
  def steps do
    [
      {"Inspect the prepared request", &show_request/1},
      {"Send the request to a worker", &send_request/1},
      {"Check reply correlation", &check_reply/1}
    ]
  end

  @impl true
  def commands, do: [{"request", "Inspect request", &show_request/1}]

  @impl true
  def close(_state), do: :ok

  defp show_request(state) do
    %{request_id: id, message: message} = state.request.data
    {:ok, state, [{"Request ID", id}, {"Message", message}]}
  end

  defp send_request(state) do
    AgentRuntime.with_agent(Worker, fn worker ->
      case AgentServer.call(worker, state.request) do
        {:ok, %{status: :committed, reply: %Signal{} = reply}} ->
          {:ok, %{state | reply: reply}, [{"Reply signal", reply.type}]}

        result ->
          {:error, {:unexpected_turn, result}}
      end
    end)
  end

  defp check_reply(state) do
    trace = Signal.Context.get_trace(state.reply)

    if (state.reply.type == "lab.round_trip.reply" and state.reply.data == state.request.data and
          trace) && trace.causation_id == state.request.id do
      {:ok, state,
       [{"Reply request ID", state.reply.data.request_id}, {"Check", "ID and message match."}]}
    else
      {:error, {:reply_mismatch, state.reply.data}}
    end
  end
end
