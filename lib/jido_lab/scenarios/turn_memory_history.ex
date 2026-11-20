defmodule JidoLab.Scenarios.TurnMemoryHistory do
  use JidoLab.Scenario, sources: ["../turn_memory.ex", "../turn_memory/workload.ex"]

  alias Jido.AI.Thread.Projection
  alias Jido.{AgentServer, Session, Thread}
  alias JidoLab.TurnMemory

  @projection_kinds [:ai_message, :ai_request_outcome]

  @impl true
  def definition do
    %{
      id: "turn-memory-history",
      packages: ~w(jido jido_ai),
      chapter: "Core",
      group: "Durable turns",
      title: "Compare full and filtered turn history",
      description:
        "Measure two caller-owned Sessions and replay the same ReAct request with each.",
      guide: """
      Each prior turn reads seven synthetic logs in two tool rounds. The caller keeps the
      entries that Jido returns. The filtered Session keeps messages, tool calls and results,
      and request outcomes. The full Session also includes model and tool attempt records.
      Compare the encoded byte counts and check that both Sessions give ReAct the same messages.
      Both replays use a scripted model.
      """,
      fields: [%{id: "turns", label: "Prior turns", default: "2", choices: ~w(1 2 4)}]
    }
  end

  @impl true
  def setup(%{"turns" => turns}), do: {:ok, %{turns: String.to_integer(turns)}}

  @impl true
  def steps do
    [
      {"Commit prior turns", &commit_prior_turns/1},
      {"Compare the history windows", &compare_history/1},
      {"Replay the request with both histories", &replay/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp commit_prior_turns(%{turns: turns} = state) do
    TurnMemory.with_agent(fn address, server ->
      result =
        Enum.reduce_while(1..turns, {:ok, []}, fn turn, {:ok, entries} ->
          with {:ok, reply} <- complete(address, server, "incident-#{turn}", session(entries)) do
            delta = Enum.map(reply.session_entries, &decode_entry/1)
            {:cont, {:ok, entries ++ delta}}
          else
            {:error, _reason} = error -> {:halt, error}
          end
        end)

      with {:ok, entries} <- result do
        {:ok, Map.put(state, :entries, entries),
         [{"Committed prior turns", to_string(turns)}, {"Tool calls per turn", "7"}]}
      end
    end)
  end

  defp compare_history(%{entries: entries, turns: turns}) do
    full = session(entries)
    filtered_entries = Enum.filter(entries, &(&1.kind in @projection_kinds))
    filtered = session(filtered_entries)

    full_bytes = encoded_bytes(full)
    filtered_bytes = encoded_bytes(filtered)

    with {:ok, messages} <- Projection.messages(full),
         {:ok, ^messages} <- Projection.messages(filtered),
         true <- filtered_bytes < full_bytes do
      omitted =
        entries |> Enum.reject(&(&1.kind in @projection_kinds)) |> Enum.frequencies_by(& &1.kind)

      {:ok, %{full: full, filtered: filtered, saved_bytes: full_bytes - filtered_bytes},
       [
         {"Prior turns", to_string(turns)},
         {"Full history", "#{length(entries)} entries, #{full_bytes} JSON bytes"},
         {"Filtered history",
          "#{length(filtered_entries)} entries, #{filtered_bytes} JSON bytes"},
         {"Excluded records", inspect(omitted)},
         {"Model messages", "#{length(messages)} in each history, with identical content"}
       ]}
    else
      {:ok, _other_messages} -> {:error, :history_projection_mismatch}
      false -> {:error, :history_size_did_not_decrease}
      {:error, _reason} = error -> error
    end
  end

  defp replay(%{full: full, filtered: filtered, saved_bytes: saved} = state) do
    TurnMemory.with_agent(fn address, server ->
      with {:ok, first} <- complete(address, server, "incident-follow-up", full),
           {:ok, second} <- complete(address, server, "incident-follow-up", filtered),
           true <- first.output == second.output do
        {:ok, state,
         [
           {"Turn status", "Both replays committed"},
           {"Tool calls", "7 in each replay"},
           {"Reply", first.output},
           {"History reduction", "#{saved} JSON bytes"},
           {"Session owner", "The caller kept both histories"}
         ]}
      else
        false -> {:error, :replay_reply_mismatch}
        {:error, _reason} = error -> error
      end
    end)
  end

  defp complete(address, server, input, session) do
    {signal, context} = TurnMemory.request(input, session)

    case Jido.call(TurnMemory, address, signal, context: context, timeout: 10_000) do
      {:ok,
       %{
         status: :committed,
         reply: %{data: %{status: :completed, tool_rounds: 2, tool_calls: 7} = reply}
       }} ->
        case AgentServer.snapshot(server) do
          %{agent: %{state: %{session: nil}}} -> {:ok, reply}
          _snapshot -> {:error, :agent_kept_caller_history}
        end

      {:ok, result} ->
        {:error, {:unexpected_turn, result.status, result.error}}

      {:error, _reason} = error ->
        error
    end
  end

  defp session(entries), do: Session.append(Session.new(id: "incident-window", now: 1), entries)
  defp encoded_bytes(session), do: session |> Session.encode() |> Jason.encode!() |> byte_size()

  defp decode_entry(encoded) do
    {:ok, entry} = Thread.Entry.decode(encoded)
    entry
  end
end
