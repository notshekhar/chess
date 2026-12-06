package bot

import "github.com/notshekhar/chess/internal/engine"

// A bot takes a draw only when the position is dead level: Stockfish's score
// shows as 0.0 in the app, which prints tenths of a pawn, so under
// levelCentipawns either way and no mate in sight. Anything else it plays on.
const levelCentipawns = 5

// DrawDepth is how deep the bot looks before answering a draw offer: deep
// enough that "level" means level, quick enough (well under a second) to
// answer at once.
const DrawDepth = 16

// AcceptsDraw says whether a bot takes a draw in a position Stockfish scores as best.
func AcceptsDraw(best engine.Line) bool {
	return !best.IsMate() && best.Score > -levelCentipawns && best.Score < levelCentipawns
}
