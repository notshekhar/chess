package review

import (
	"context"
	"fmt"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
)

// Analyzer is the slice of the engine the review needs, so tests can fake it.
type Analyzer interface {
	Analyze(ctx context.Context, fen string, opts engine.Options, onLine func(engine.Line)) (*engine.Result, error)
}

// Eval is a score from White's point of view. Mate is the signed distance to
// mate (positive: White mates); CP still carries a saturated value then, so
// the graph can plot it.
type Eval struct {
	CP   int `json:"cp"`
	Mate int `json:"mate"`
}

// PositionResult is the evaluation of position Index (0 is the start).
type PositionResult struct {
	Index int    `json:"index"`
	Eval  Eval   `json:"eval"`
	Best  string `json:"best,omitempty"` // UCI
}

// MoveResult is the verdict on move Index (0 is the first move).
type MoveResult struct {
	Index    int     `json:"index"`
	Class    Class   `json:"class"`
	Best     string  `json:"best,omitempty"` // what the engine preferred, UCI
	Accuracy float64 `json:"accuracy"`
	Idea     Idea    `json:"idea"`
}

// Summary closes a finished review.
type Summary struct {
	Accuracy Sides            `json:"accuracy"`
	Counts   map[string]Tally `json:"counts"` // "w" and "b"
}

// Sides holds one number per colour.
type Sides struct {
	White float64 `json:"w"`
	Black float64 `json:"b"`
}

// Tally counts verdicts.
type Tally map[Class]int

// Sink receives results as they are found.
type Sink interface {
	Position(PositionResult)
	Move(MoveResult)
}

// searched is one position's engine verdict, kept from the mover's view for classification.
type searched struct {
	pos       chess.Position
	white     Eval
	best      chess.Move
	hasBest   bool
	gap       float64
	hasGap    bool
	moverEval float64
	pv        []string // the engine's best line from here, UCI
}

// Run reviews the game from startFEN through moves (UCI). It searches every
// position to depth at MultiPV 2: the second line is what tells a "great"
// only-move apart from a merely best one.
func Run(ctx context.Context, a Analyzer, startFEN string, moves []string, depth int, sink Sink) (*Summary, error) {
	pos, err := chess.ParseFEN(startFEN)
	if err != nil {
		return nil, err
	}
	positions, played, err := replay(pos, moves)
	if err != nil {
		return nil, err
	}
	tally := newTally(positions[0].SideToMove())
	var prev searched
	for i, p := range positions {
		cur, err := search(ctx, a, p, depth, i == 0)
		if err != nil {
			return nil, err
		}
		best := ""
		if cur.hasBest {
			best = cur.best.String()
		}
		sink.Position(PositionResult{Index: i, Eval: cur.white, Best: best})
		if i > 0 {
			var earlier *chess.Position
			last := chess.NoMove
			if i >= 2 {
				earlier, last = &positions[i-2], played[i-2]
			}
			m := verdict(prev, cur, played[i-1], last, earlier, i-1)
			tally.add(m)
			sink.Move(m)
		}
		prev = cur
	}
	return tally.summary(), nil
}

func replay(start chess.Position, moves []string) ([]chess.Position, []chess.Move, error) {
	positions := []chess.Position{start}
	played := make([]chess.Move, 0, len(moves))
	pos := start
	for i, u := range moves {
		m, err := pos.ParseUCI(u)
		if err != nil {
			return nil, nil, fmt.Errorf("review: move %d: %w", i+1, err)
		}
		pos = pos.MakeMove(m)
		positions = append(positions, pos)
		played = append(played, m)
	}
	return positions, played, nil
}

// search evaluates one position; game-over positions are scored by the rules.
func search(ctx context.Context, a Analyzer, p chess.Position, depth int, newGame bool) (searched, error) {
	s := searched{pos: p}
	if len(p.LegalMoves()) == 0 {
		if p.InCheck() {
			s.moverEval = -engine.MateScore
		}
		s.white = whiteView(p, s.moverEval, 0)
		return s, nil
	}
	res, err := a.Analyze(ctx, p.FEN(), engine.Options{Depth: depth, MultiPV: 2, NewGame: newGame}, nil)
	if err != nil {
		return s, err
	}
	if len(res.Lines) == 0 {
		return s, fmt.Errorf("review: no evaluation for %s", p.FEN())
	}
	top := res.Lines[0]
	s.moverEval = float64(top.Score)
	s.white = whiteView(p, s.moverEval, top.Mate)
	s.pv = top.PV
	if m, err := p.ParseUCI(res.Best); err == nil {
		s.best, s.hasBest = m, true
	}
	if len(res.Lines) > 1 {
		s.gap, s.hasGap = float64(top.Score-res.Lines[1].Score), true
	}
	return s, nil
}

func whiteView(p chess.Position, moverScore float64, moverMate int) Eval {
	if p.SideToMove() == chess.White {
		return Eval{CP: int(moverScore), Mate: moverMate}
	}
	return Eval{CP: -int(moverScore), Mate: -moverMate}
}

// verdict rates the move that led from before to after. The mover's eval
// after is the negation of the opponent's eval in the new position.
func verdict(before, after searched, played, last chess.Move, earlier *chess.Position, index int) MoveResult {
	evalBefore := before.moverEval
	evalAfter := -after.moverEval
	loss := max(0, evalBefore-evalAfter)
	// Two independent searches disagree by tens of centipawns; the engine's
	// own choice should never read as a loss.
	if before.hasBest && played == before.best {
		loss = 0
	}
	class := Classify(Input{
		Played: played, Best: before.best, HasBest: before.hasBest,
		Loss: loss, OnlyMoveGap: before.gap, HasGap: before.hasGap,
		EvalBeforeMover: evalBefore, EvalAfterMover: evalAfter,
		Before: &before.pos, After: &after.pos,
	})
	if class == Great && forced(&before.pos, &after.pos, played, last, earlier) {
		class = Best
	}
	best := ""
	if before.hasBest {
		best = before.best.String()
	}
	accuracy := MoveAccuracy(WinPercent(evalBefore), WinPercent(evalAfter))
	if loss == 0 {
		accuracy = 100
	}
	return MoveResult{Index: index, Class: class, Best: best, Accuracy: accuracy, Idea: explain(before, after, played, earlier, class)}
}

// forced reports a move anyone would find: getting out of check, capturing
// the piece that just moved (last is the opponent's move), or taking back
// material just lost. The second line is far worse there by nature, so such
// moves are best, never great.
func forced(before, after *chess.Position, played, last chess.Move, earlier *chess.Position) bool {
	if before.InCheck() {
		return true
	}
	if _, _, capture := before.PieceAt(played.To()); capture && last != chess.NoMove && last.To() == played.To() {
		return true
	}
	_, retook := takesBack(before, after, played, earlier)
	return retook
}

// tally keeps per-side counts and accuracy sums while the review runs.
type tally struct {
	firstMover chess.Color
	counts     map[string]Tally
	sum, n     [2]float64
}

func newTally(firstMover chess.Color) *tally {
	return &tally{firstMover: firstMover, counts: map[string]Tally{"w": {}, "b": {}}}
}

func (t *tally) add(m MoveResult) {
	side := t.firstMover
	if m.Index%2 == 1 {
		side = side.Opposite()
	}
	key := "w"
	if side == chess.Black {
		key = "b"
	}
	t.counts[key][m.Class]++
	t.sum[side] += m.Accuracy
	t.n[side]++
}

func (t *tally) summary() *Summary {
	mean := func(c chess.Color) float64 {
		if t.n[c] == 0 {
			return 0
		}
		return t.sum[c] / t.n[c]
	}
	return &Summary{Accuracy: Sides{White: mean(chess.White), Black: mean(chess.Black)}, Counts: t.counts}
}
