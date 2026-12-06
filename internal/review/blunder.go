package review

import (
	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
)

// costDepth is how many plies of each engine line are played out to see what
// a move costs: enough for a capture, its recapture and one more trade to settle.
const costDepth = 6

// materialSlip is how much material (pawns) a move must cost against the
// best line to count as losing material: Chess.com's blunders since Review
// V2 "lose material or the game", so a pawn or more.
const materialSlip = 1

// matedFrom is the eval (centipawns, the side to move's view) from which the
// engine is reporting a forced mate rather than a position.
const matedFrom = engine.MateScore - 1000

// losesMaterialOrGame reports whether the move walks into a forced mate, or
// ends the engine's line a pawn or more down on what the best move's line
// keeps. A move that can't be checked keeps its grade.
func losesMaterialOrGame(before, after searched) bool {
	if after.moverEval >= matedFrom {
		return true
	}
	n := min(costDepth, len(after.pv), len(before.pv)-1)
	if n < 0 {
		return true
	}
	played, ok := playOut(after.pos, after.pv[:n])
	best, okBest := playOut(before.pos, before.pv[:n+1])
	if !ok || !okBest {
		return true
	}
	mover := before.pos.SideToMove()
	return balance(&best, mover)-balance(&played, mover) >= materialSlip
}

// playOut plays a line of UCI moves from pos.
func playOut(pos chess.Position, line []string) (chess.Position, bool) {
	for _, u := range line {
		m, err := pos.ParseUCI(u)
		if err != nil {
			return pos, false
		}
		pos = pos.MakeMove(m)
	}
	return pos, true
}

// balance is side's material lead in pawns.
func balance(pos *chess.Position, side chess.Color) float64 {
	return material(pos, side) - material(pos, side.Opposite())
}
