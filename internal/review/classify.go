// Package review rates every move of a game with Stockfish: which move was a
// blunder, which was brilliant, and how accurate each side played.
//
// The verdicts follow Chess.com's published rules (docs/chess/brilliant-moves.md):
// moves are graded by the winning chances they give away, a brilliant move is
// the engine's own choice that offers real material, and a miss is a chance
// the opponent's mistake gave you, let go.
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
	Miss       Class = "miss"
	Blunder    Class = "blunder"
	// Book is opening theory: a known line, graded before anything else.
	Book Class = "book"
	// Forced is the only legal move.
	Forced Class = "forced"
)

// Input is everything Classify needs about one move. Evals are centipawns
// from the mover's point of view; losses are win-% (0..100).
type Input struct {
	Played  chess.Move
	Best    chess.Move
	HasBest bool
	// Lost is the win-% the move gives away versus the best move.
	Lost float64
	// OnlyMoveGap is how far (centipawns) the best move beats the second best.
	OnlyMoveGap float64
	HasGap      bool
	// OpponentLost is the win-% the opponent's last move gave away: their
	// mistake, which a miss fails to punish. 0 when there was none.
	OpponentLost float64
	// LosesMaterial: the move walks into mate or ends the engine's line a
	// pawn or more down on the best one. Without it a big loss is a mistake.
	LosesMaterial bool

	EvalBeforeMover float64
	EvalAfterMover  float64

	Before *chess.Position // position before the move
	After  *chess.Position // position after the move
}

// Win-% lost at which each grade starts: Chess.com's expected-points bands
// (0.02, 0.05, 0.10, 0.20) on a 0..100 scale.
const (
	goodFrom       = 2
	inaccuracyFrom = 5
	mistakeFrom    = 10
	blunderFrom    = 20
)

// greatCeiling is the mover's eval (centipawns) above which no move is called
// great: past roughly a piece up, the second-best move is often far worse,
// yet finding the best one is routine (decided 2026-12-05).
const greatCeiling = 300

// stillWinning is the eval (centipawns) a sacrifice isn't needed above: if
// the second-best move keeps you this far ahead, you were winning without it.
const stillWinning = 700

// notWorseFloor is how far below level a sacrifice may leave you and still
// be brilliant: two separate searches of one position differ by this much.
const notWorseFloor = -30

// missChance is how winning (win-%) the opponent's mistake must have left
// you for letting it go to count as a miss.
const missChance = 70

// Classify returns the verdict for a move.
func Classify(in Input) Class {
	isBest := in.HasBest && in.Played == in.Best
	if isBest && brilliant(in) {
		return Brilliant
	}
	if isBest && great(in) {
		return Great
	}
	if isBest {
		return Best
	}
	class := byLoss(in.Lost)
	if class == Blunder && !in.LosesMaterial {
		class = Mistake
	}
	if missed(in, class) {
		return Miss
	}
	return class
}

// Plain is the engine-only grade the "plain ratings" setting shows: the
// engine's own move is best, anything else is graded by the win-% it gives
// away, with no brilliant, great, book, forced, miss or material rules.
func Plain(isBest bool, lost float64) Class {
	if isBest {
		return Best
	}
	return byLoss(lost)
}

// byLoss grades a move that isn't the engine's choice by the win-% it gives away.
func byLoss(lost float64) Class {
	switch {
	case lost < goodFrom:
		return Excellent
	case lost < inaccuracyFrom:
		return Good
	case lost < mistakeFrom:
		return Inaccuracy
	case lost < blunderFrom:
		return Mistake
	default:
		return Blunder
	}
}

// great: the only move. The second best gives away a mistake's worth of
// winning chances, and the mover wasn't already winning comfortably.
// Taking a free piece is obvious, however much worse the rest are.
func great(in Input) bool {
	if !in.HasGap || in.EvalBeforeMover >= greatCeiling || takesFree(in.Before, in.Played) {
		return false
	}
	return WinPercent(in.EvalBeforeMover)-WinPercent(in.EvalBeforeMover-in.OnlyMoveGap) >= mistakeFrom
}

// brilliant: the engine's own move offers real material, you're not worse
// for it, and you needed it. Moves anyone has to play aren't brilliant.
func brilliant(in Input) bool {
	switch {
	case in.Before.InCheck(), in.Played.IsPromotion():
		return false
	case in.EvalAfterMover < notWorseFloor:
		return false
	case secondBest(in) >= stillWinning:
		return false
	}
	return offersMaterial(in.Before, in.After, in.Played)
}

// secondBest is the mover's eval had they played the second-best move; with
// only one line searched, the move's own result stands in for it.
func secondBest(in Input) float64 {
	if in.HasGap {
		return in.EvalBeforeMover - in.OnlyMoveGap
	}
	return in.EvalAfterMover
}

// missed: the opponent's last move handed you a winning chance and this
// move gave it back, at least a mistake's worth.
func missed(in Input, class Class) bool {
	if in.OpponentLost < mistakeFrom || (class != Mistake && class != Blunder) {
		return false
	}
	return WinPercent(in.EvalBeforeMover) >= missChance
}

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
