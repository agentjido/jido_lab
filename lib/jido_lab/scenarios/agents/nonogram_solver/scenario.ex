defmodule Jido.Lab.NonogramSolver do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.NonogramSolver.Puzzle

  @puzzles [
    %{
      name: "Cross",
      rows: [[1], [3], [5], [3], [1]],
      columns: [[1], [3], [5], [3], [1]]
    },
    %{
      name: "Two bands",
      rows: [[2, 3], [6], [], [1], [5]],
      columns: [[2, 2], [2, 1], [1, 1], [2, 1], [2, 1], [2]]
    }
  ]

  defmodule Worker do
    use Jido.Agent, name: "lab_nonogram_solver"

    routes do
      signal_source("/lab/nonogram")

      route "lab.nonogram.solve", as: :solve do
        action input,
          schema:
            Jido.Joi.object(%{
              rows: Jido.Joi.list(Jido.Joi.list(Jido.Joi.integer() |> Jido.Joi.min(1))),
              columns: Jido.Joi.list(Jido.Joi.list(Jido.Joi.integer() |> Jido.Joi.min(1)))
            }) do
          {:ok, Jido.Lab.NonogramSolver.Puzzle.solve(input)}
        end

        state(:unchanged)
        reply("lab.nonogram.solved", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "nonogram-solver",
      primary_agent: %{
        module: Jido.Lab.NonogramSolver.Worker,
        file: "scenario.ex",
        focus: "defmodule Worker do"
      },
      summary: "Solve two picture puzzles and check every row and column clue.",
      packages: ~w(jido),
      fixture: "Two fixed nonograms and scripted evidence review"
    }
  end

  @impl true
  def steps do
    Enum.map(@puzzles, fn puzzle ->
      {"Solve and grade #{puzzle.name}", fn state -> prove(state, puzzle) end}
    end)
  end

  def puzzles, do: @puzzles

  def exercise(puzzle) do
    Runtime.with_agent(Worker, fn agent ->
      case Jido.AgentServer.call(agent, Worker.solve_signal!(puzzle)) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: error}} -> {:error, error}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove(state, puzzle) do
    with {:ok, %{status: :solved, grid: grid}} <- exercise(puzzle),
         {:ok, counts} <- Puzzle.grade(puzzle, grid),
         {:ok, review} <-
           ScriptedReview.run(
             "Review the grid and check that every row and column clue was graded.",
             %{puzzle: puzzle, grid: grid, checked: counts},
             "The grid has the expected runs in each row and column."
           ) do
      {:ok, state,
       [
         {"Grid", Enum.join(grid, "\n")},
         {"Clues checked", "#{counts.rows} rows and #{counts.columns} columns"},
         {"Scripted model review", review}
       ]}
    else
      {:ok, %{status: :unsatisfiable}} -> {:error, :unsatisfiable_fixture}
      {:error, _} = error -> error
    end
  end
end
