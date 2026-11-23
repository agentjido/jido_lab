defmodule Jido.Lab.ChessEndgames do
  use Jido.Lab.Scenario, sources: ["../../../../../priv/lab_chess/endgame.mjs"]

  alias Jido.Lab.{Runtime, ScriptedReview}

  @positions [
    %{name: "Rook on the back rank", fen: "7k/8/6K1/8/8/8/8/R7 w - - 0 1", move_limit: 1},
    %{name: "Queen with two defenses", fen: "8/8/8/6Q1/5K2/8/7k/8 w - - 0 1", move_limit: 2}
  ]

  defmodule Player do
    use Jido.Agent, name: "lab_chess_endgames"

    routes do
      signal_source("/lab/endgame")

      route "lab.endgame.play", as: :play do
        action %{}, context: context do
          Jido.Lab.ChessEndgames.run_board(context.signal.data)
        end

        state(:unchanged)
        reply("lab.endgame.scored", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "chess-endgames",
      summary: "Play two fixed endgames and score checkmate within the move limit.",
      packages: ~w(jido),
      fixture: "Two chess positions, legal move replay, and scripted evidence review"
    }
  end

  @impl true
  def steps do
    [{"Play both endgames and score the wins", &prove/1}]
  end

  def positions, do: @positions

  def play(request) do
    Runtime.with_agent(Player, fn agent ->
      case Jido.AgentServer.call(agent, Player.play_signal!(request)) do
        {:ok, %{status: :committed, reply: %{data: outcome}}} -> {:ok, outcome}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  def run_board(request) do
    if node = System.find_executable("node") do
      script = Application.app_dir(:jido_lab, "priv/lab_chess/endgame.mjs")

      case System.cmd(node, [script, Jason.encode!(request)], stderr_to_stdout: true) do
        {output, 0} -> Jason.decode(output)
        {output, _status} -> {:error, {:chess_fixture, String.trim(output)}}
      end
    else
      {:error, :node_required_for_chess_fixture}
    end
  end

  defp prove(state) do
    [rook, queen] = @positions

    with {:ok, %{"score" => 1} = first} <- play(rook),
         {:ok, %{"score" => 1} = second} <- play(queen),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the two played lines, their checkmates, and their attacking move limits.",
             Enum.zip_with(@positions, [first, second], &Map.put(&1, :result, &2)),
             "The rook wins in one move. The queen wins in two moves. Two of two games are won."
           ) do
      {:ok, state,
       [
         {"Rook endgame", line(first)},
         {"Queen endgame", line(second)},
         {"Wins within the limit", "2 of 2"},
         {"Scripted model review", review}
       ]}
    else
      {:ok, result} -> {:error, {:endgame_did_not_win, result}}
      {:error, _} = error -> error
    end
  end

  defp line(%{"line" => moves, "attacker_moves" => count}) do
    "#{Enum.join(moves, " ")} | #{count} attacking #{if count == 1, do: "move", else: "moves"}"
  end
end
