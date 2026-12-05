package review

import (
	"math"
	"strconv"
	"strings"
)

// A game rating: the rating a side's play in this one game looks like.
//
// The model was fitted on 92,517 player-games from lichess.org's April 2017
// database (every game there with Stockfish evals), 80% to fit and 20% held
// out. Off by this much on average on the held-out games, against guessing
// the average rating every time:
//
//	bullet     213 (guess 226)    rapid      196 (guess 221)
//	blitz      223 (guess 243)    classical  173 (guess 204)
//
// So it's a rough read of one game, not a rating; a published curve
// (5189 − 849·ln ACPL) did worse than guessing, at 383–470.

// ratingInput is what the estimate reads from one side's moves, worked out
// the way the fit was: evals capped at ±10 pawns, and moves skipped when the
// game was already decided before and after them.
type ratingInput struct {
	loss, accuracy float64
	n              int
}

// evalCap is where an eval counts as decided, mates included.
const evalCap = 1000

func (r *ratingInput) add(before, after Eval, moverIsWhite bool) {
	b, a := capped(before), capped(after)
	if math.Abs(b) >= evalCap && math.Abs(a) >= evalCap && (b > 0) == (a > 0) {
		return
	}
	if !moverIsWhite {
		b, a = -b, -a
	}
	r.loss += max(0, b-a)
	r.accuracy += MoveAccuracy(WinPercent(b), WinPercent(a))
	r.n++
}

func capped(e Eval) float64 {
	if e.Mate != 0 {
		return math.Copysign(evalCap, float64(e.Mate))
	}
	return max(-evalCap, min(evalCap, float64(e.CP)))
}

// minRatedMoves is the fewest judged moves a side needs for a game rating.
const minRatedMoves = 5

// estimate is the game rating, or 0 when the side made too few judged moves.
func (r ratingInput) estimate(speed Speed, gameMoves int) int {
	if r.n < minRatedMoves {
		return 0
	}
	m := ratingModels[speed]
	acpl, accuracy := r.loss/float64(r.n), r.accuracy/float64(r.n)
	length := float64(min(gameMoves, 60)) / 60
	rating := m.intercept + m.logLoss*math.Log(acpl+5) + m.accuracy*accuracy + m.length*length
	return int(math.Round(max(100, min(3000, rating))))
}

// Speed is lichess's band for a clock, by its estimated duration: base
// seconds plus 40 times the increment.
type Speed int

const (
	Bullet Speed = iota
	Blitz
	Rapid
	Classical
)

// SpeedOf reads a PGN TimeControl tag ("180+2"). A game without one counts
// as blitz, the most played; a daily game ("1/259200") as classical.
func SpeedOf(timeControl string) Speed {
	if strings.Contains(timeControl, "/") {
		return Classical
	}
	base, inc, _ := strings.Cut(timeControl, "+")
	b, err := strconv.Atoi(base)
	if err != nil {
		return Blitz
	}
	i, _ := strconv.Atoi(inc)
	switch est := b + 40*i; {
	case est < 180:
		return Bullet
	case est < 480:
		return Blitz
	case est < 1500:
		return Rapid
	default:
		return Classical
	}
}

type ratingModel struct{ intercept, logLoss, accuracy, length float64 }

// Least squares on ln(ACPL+5), mean accuracy and game length (moves, capped at 60, over 60).
var ratingModels = map[Speed]ratingModel{
	Bullet:    {1890.62, -115.85, 0.46, 392.78},
	Blitz:     {1146.62, -105.59, 9.07, 246.63},
	Rapid:     {1172.73, -108.44, 9.33, 192.43},
	Classical: {1235.50, -116.07, 8.32, 149.18},
}
