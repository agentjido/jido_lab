# Nonogram solver

A standalone Jido agent fills a picture puzzle from clues. Each clue
gives the lengths of consecutive filled cells in one line. The solver
tries valid rows and keeps only the options that can still satisfy the
column clues.

## Expected result

The agent solves a 5 by 5 cross and a 5 by 6 puzzle with an empty row.
A separate grader counts the filled runs in every row and column. It
rejects a grid with valid rows and incorrect columns. The agent returns
no grid when the clues contradict each other.

## Run and verify

Open `/workbench/nonogram-solver`, start a run, and run both steps. The
workbench shows the filled cells as `#` and the empty cells as `.`. A
scripted model reviews the evidence after the deterministic grader passes.
Both puzzles run locally.

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver
```
