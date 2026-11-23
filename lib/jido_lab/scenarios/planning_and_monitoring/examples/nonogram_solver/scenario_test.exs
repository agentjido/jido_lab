defmodule Jido.Lab.NonogramSolverTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.NonogramSolver
  alias Jido.Lab.NonogramSolver.Puzzle

  @moduletag :lab_verification

  test "a Jido agent solves both puzzles and every clue matches" do
    [cross, bands] = NonogramSolver.puzzles()

    assert {:ok, %{status: :solved, grid: cross_grid}} = NonogramSolver.exercise(cross)
    assert cross_grid == ["..#..", ".###.", "#####", ".###.", "..#.."]
    assert Puzzle.grade(cross, cross_grid) == {:ok, %{rows: 5, columns: 5}}

    assert {:ok, %{status: :solved, grid: bands_grid}} = NonogramSolver.exercise(bands)
    assert bands_grid == ["##.###", "######", "......", "#.....", "#####."]
    assert Puzzle.grade(bands, bands_grid) == {:ok, %{rows: 5, columns: 6}}
  end

  test "the grader rejects wrong columns even when all row clues match" do
    [cross | _] = NonogramSolver.puzzles()
    moved_cell = ["#....", ".###.", "#####", ".###.", "..#.."]
    wrong_row = ["##..." | tl(moved_cell)]

    assert Puzzle.grade(cross, moved_cell) == {:error, :column_clues}
    assert Puzzle.grade(cross, wrong_row) == {:error, :row_clues}
    assert Puzzle.grade(cross, tl(moved_cell)) == {:error, :invalid_grid}
  end

  test "contradictory clues return no grid through the agent" do
    assert NonogramSolver.exercise(%{rows: [[1]], columns: [[]]}) ==
             {:ok, %{status: :unsatisfiable}}
  end
end
