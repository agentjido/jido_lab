defmodule Jido.Lab.RequestReply do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../runtime.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jido.{AgentServer, Signal}
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "lab-request-reply",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.round_trip.request")
      },
      packages: ~w(jido jido_signal),
      summary: "Send a request to a Jido worker and verify that the reply carries the same ID.",
      fields: [%{id: "message", label: "Request message", default: "Check the order"}]
    }
  end

  @impl true
  def setup(%{"message" => message}) do
    id = "request-#{System.unique_integer([:positive])}"

    {:ok,
     %{request: IncidentAgent.round_trip_signal!(%{request_id: id, message: message}), reply: nil}}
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

  defp show_request(state) do
    %{request_id: id, message: message} = state.request.data
    {:ok, state, [{"Request ID", id}, {"Message", message}]}
  end

  defp send_request(state) do
    Runtime.with_agent(IncidentAgent, fn worker ->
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
