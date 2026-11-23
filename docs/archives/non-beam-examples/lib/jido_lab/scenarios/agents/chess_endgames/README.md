# Chess endgames

A standalone Jido agent plays two fixed chess positions. It searches legal
moves for a forced checkmate. The attacker chooses the shortest win. The
defender chooses the longest line and can reject a candidate win by drawing
or escaping checkmate. A fresh board replays the selected line for scoring.

## Expected result

The rook wins in one attacking move. The queen wins in two attacking moves
and can mate after either legal defense. The score is two wins out of two.
A one-move limit gives the queen zero points. An illegal move or a line
that ends without checkmate also gives zero points.

## Run and verify

Run `mix setup` to install the pinned local chess rules library. Open
`/workbench/chess-endgames`, select **Start run**, and run the proof step.
The board and both players run locally. A scripted model reviews the
recorded checkmates and move counts.

```sh
mix test lib/jido_lab/scenarios/agents/chess_endgames
```
