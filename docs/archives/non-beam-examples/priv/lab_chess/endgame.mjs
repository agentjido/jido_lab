import { Chess } from "chess.js";

function forcedMate(board, winner, pliesLeft) {
  if (board.isCheckmate()) return board.turn() === winner ? null : [];
  if (pliesLeft === 0 || board.isDraw()) return null;

  const attacking = board.turn() === winner;
  let selected = null;

  for (const move of board.moves().sort()) {
    board.move(move, { strict: true });
    const continuation = forcedMate(board, winner, pliesLeft - 1);
    board.undo();

    if (continuation === null) {
      if (!attacking) return null;
      continue;
    }

    const line = [move, ...continuation];
    if (!selected || (attacking ? line.length < selected.length : line.length > selected.length)) {
      selected = line;
    }
    if (attacking && selected.length === 1) break;
  }

  return selected;
}

function score(fen, moveLimit, line) {
  const board = new Chess(fen);
  const attacker = board.turn();
  let attackerMoves = 0;
  let defenses = [];

  for (const [index, move] of line.entries()) {
    if (board.isGameOver() || !board.moves().includes(move)) {
      return { status: "illegal_move", at: index + 1, move, score: 0 };
    }
    if (board.turn() === attacker) attackerMoves++;
    if (attackerMoves > moveLimit) return { status: "over_limit", score: 0 };

    board.move(move, { strict: true });
    if (index === 0) defenses = board.moves().sort();
  }

  const won = board.isCheckmate() && board.turn() !== attacker;
  return {
    status: won ? "won" : "no_mate",
    score: won ? 1 : 0,
    line,
    attacker_moves: attackerMoves,
    defenses,
    final_fen: board.fen()
  };
}

function run({ fen, move_limit: moveLimit, line }) {
  if (!Number.isInteger(moveLimit) || moveLimit < 1 || moveLimit > 2) {
    throw new Error("The endgame fixture accepts a limit of one or two attacking moves.");
  }
  if (line !== undefined) return score(fen, moveLimit, line);

  const board = new Chess(fen);
  const chosen = forcedMate(board, board.turn(), 2 * moveLimit - 1);

  if (chosen === null) return { status: "no_forced_mate", score: 0, line: [] };
  return score(fen, moveLimit, chosen);
}

try {
  process.stdout.write(JSON.stringify(run(JSON.parse(process.argv[2]))));
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
