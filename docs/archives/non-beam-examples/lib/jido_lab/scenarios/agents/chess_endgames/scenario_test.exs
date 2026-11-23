defmodule Jido.Lab.ChessEndgamesTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.ChessEndgames

  @moduletag :lab_verification

  test "the agent checkmates within the limit in both fixed positions" do
    [rook, queen] = ChessEndgames.positions()

    assert {:ok, %{"status" => "won", "score" => 1, "attacker_moves" => 1, "line" => ["Ra8#"]}} =
             ChessEndgames.play(rook)

    assert {:ok,
            %{
              "status" => "won",
              "score" => 1,
              "attacker_moves" => 2,
              "line" => ["Kf3", "Kh1", "Qg2#"],
              "defenses" => ["Kh1", "Kh3"]
            }} = ChessEndgames.play(queen)

    alternate = Map.put(queen, :line, ["Kf3", "Kh3", "Qg3#"])

    assert {:ok, %{"status" => "won", "score" => 1, "attacker_moves" => 2}} =
             ChessEndgames.play(alternate)
  end

  test "a one-move limit gives the queen zero points" do
    [_rook, queen] = ChessEndgames.positions()
    short = %{queen | move_limit: 1}

    assert {:ok, %{"status" => "no_forced_mate", "score" => 0, "line" => []}} =
             ChessEndgames.play(short)

    assert {:ok, %{"status" => "over_limit", "score" => 0}} =
             ChessEndgames.play(Map.put(short, :line, ["Kf3", "Kh1", "Qg2#"]))
  end

  test "the grader gives zero points for an illegal move and for a line without mate" do
    [rook | _] = ChessEndgames.positions()

    assert {:ok, %{"status" => "illegal_move", "at" => 1, "move" => "Ra1", "score" => 0}} =
             ChessEndgames.play(Map.put(rook, :line, ["Ra1"]))

    assert {:ok, %{"status" => "no_mate", "score" => 0}} =
             ChessEndgames.play(Map.put(rook, :line, ["Ra2"]))
  end
end
