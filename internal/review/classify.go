// Package review rates every move of a game with Stockfish: which move was a
// blunder, which was brilliant, and how accurate each side played.
//
// The thresholds are ported from the browser version of this project, which was
// checked against known games (the Fried Liver's 6.Nxf7 must come out
// brilliant, 5...Nxd5 an inaccuracy).
package review

import (
	"math"

	"github.com/notshekhar/chess/internal/chess"
)

// Class is a move's verdict, in descending order of quality.
type Class string

const (
	Brilliant  Class = "brilliant"
	Great      Class = "great"
	Best       Class = "best"
	Excellent  Class = "excellent"
	Good       Class = "good"
	Inaccuracy Class = "inaccuracy"
	Mistake    Class = "mistake"
	Blunder    Class = "blunder"
)

// pieceValue is the usual pawn-unit material count.
var pieceValue = [7]float64{1, 3, 3, 5, 9, 0, 0}

// Input is everything Classify needs about one move.
type Input struct {
	Played      chess.Move
	Best        chess.Move
	HasBest     bool
	Loss        float64 // centipawns given up versus the best move
	OnlyMoveGap float64 // how much the best move beats the second best
	HasGap      bool

	EvalBeforeMover float64 // centipawns before, from the mover's point of view
	EvalAfterMover  float64

	Before *chess.Position // position before the move
	After  *chess.Position // position after the move
}

// greatCeiling is the mover's eval (centipawns) above which no move is called
// great: past roughly a piece up, the game is already won.
const greatCeiling = 300

// Classify returns the verdict for a move.
func Classify(in Input) Class {
	isBest := in.HasBest && in.Played == in.Best

	// Brilliant: a sound sacrifice. Real material goes, the move is still
	// essentially the engine's choice, the position does not collapse, and the
	// player was not already winning easily. A sacrifice while crushing is
	// cleanup, not brilliance.
	if in.Loss <= 15 &&
		in.EvalAfterMover > -80 &&
		in.EvalBeforeMover < 400 &&
		MaterialGivenUp(in.Before, in.After, in.Played) >= 1.5 {
		return Brilliant
	}

	// Great: the only move that holds. Meaningless without a second line to
	// compare against, which is why review searches at MultiPV 2. Like a
	// brilliancy, it doesn't count when the mover was already winning easily:
	// in a won position the second-best move is often far worse, yet finding
	// the best one is routine.
	if isBest && in.HasGap && in.OnlyMoveGap >= 150 && in.EvalBeforeMover < greatCeiling {
		return Great
	}

	switch {
	case isBest:
		return Best
	case in.Loss < 20:
		return Excellent
	case in.Loss < 60:
		return Good
	case in.Loss < 110:
		return Inaccuracy
	case in.Loss < 280:
		return Mistake
	default:
		return Blunder
	}
}

// MaterialGivenUp is the net material, in pawns, the mover hands over if the
// opponent takes on the destination square. Positive means the mover came out
// down material.
//
// It is a light static exchange evaluation: what was captured, minus what the
// cheapest attacker wins, plus what comes back if the square is defended. Full
// SEE would be more accurate on long exchange sequences, but this is only ever
// asked "was that a real sacrifice", and it answers that.
func MaterialGivenUp(before, after *chess.Position, m chess.Move) float64 {
	to := m.To()
	moved, movedColor, ok := after.PieceAt(to)
	if !ok {
		return 0
	}

	// What the move captured, valued from the position before it.
	var capturedValue float64
	if p, _, ok := before.PieceAt(to); ok {
		capturedValue = pieceValue[p]
	} else if m.IsEnPassant() {
		capturedValue = pieceValue[chess.Pawn]
	}

	// The cheapest enemy piece that can take on the square.
	them := movedColor.Opposite()
	attackers := after.AttackersTo(to, after.Occupied()) & after.ColorBB(them)
	if attackers == 0 {
		return 0
	}
	cheapest := math.Inf(1)
	for _, p := range []chess.Piece{chess.Pawn, chess.Knight, chess.Bishop, chess.Rook, chess.Queen, chess.King} {
		if attackers&after.PieceBB(p) != 0 {
			cheapest = pieceValue[p]
			break
		}
	}
	if math.IsInf(cheapest, 1) {
		return 0
	}

	// If we defend the square we win the attacker back.
	var recapture float64
	defenders := after.AttackersTo(to, after.Occupied()) & after.ColorBB(movedColor)
	if defenders&^bbOf(to) != 0 {
		recapture = cheapest
	}
	return pieceValue[moved] - capturedValue - recapture
}

// bbOf is the single-square bitboard for sq, used to exclude the moved piece
// from its own defender set.
func bbOf(sq chess.Square) uint64 { return 1 << uint(sq) }

// MoveAccuracy scores a single move on 0..100 from the win probability it gave
// away, using Lichess' curve so the numbers match what players see elsewhere.
//
// The published curve bottoms out at 99.9999 rather than 100, so a move that
// loses nothing has to be special-cased or a flawless game never reads 100%.
func MoveAccuracy(winPercentBefore, winPercentAfter float64) float64 {
	drop := winPercentBefore - winPercentAfter
	if drop <= 0 {
		return 100
	}
	acc := 103.1668*math.Exp(-0.04354*drop) - 3.1669
	return math.Max(0, math.Min(100, acc))
}

// WinPercent converts a centipawn score into the chance of winning, on 0..100.
// This is Lichess' logistic fit, so accuracy numbers match what players know.
func WinPercent(cp float64) float64 {
	cp = math.Max(-3000, math.Min(3000, cp))
	return 50 + 50*(2/(1+math.Exp(-0.00368208*cp))-1)
}
