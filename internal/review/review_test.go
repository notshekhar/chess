package review

import (
	"context"
	"testing"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
)

type collect struct {
	positions []PositionResult
	moves     []MoveResult
}

func (c *collect) Position(p PositionResult) { c.positions = append(c.positions, p) }
func (c *collect) Move(m MoveResult)         { c.moves = append(c.moves, m) }

func stockfish(t *testing.T) *engine.Engine {
	t.Helper()
	path, err := engine.Find("")
	if err != nil {
		t.Skip("stockfish not installed:", err)
	}
	e, err := engine.Start(path, 2, 32)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { e.Close() })
	return e
}

// Scholar's mate: 3...Nf6?? walks into 4.Qxf7#, which the engine must find.
func TestReviewScholarsMate(t *testing.T) {
	moves := []string{"e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"}
	var got collect
	sum, err := Run(context.Background(), []Analyzer{stockfish(t)}, nil, chess.StartFEN, moves, 10, Blitz, &got)
	if err != nil {
		t.Fatal(err)
	}
	if len(got.positions) != 8 || len(got.moves) != 7 {
		t.Fatalf("%d positions, %d moves", len(got.positions), len(got.moves))
	}
	if c := got.moves[5].Class; c != Blunder {
		t.Errorf("3...Nf6 is %q, want blunder", c)
	}
	if c := got.moves[6].Class; c != Best && c != Great {
		t.Errorf("4.Qxf7# is %q, want best or great", c)
	}
	if e := got.positions[7].Eval; e.CP != engine.MateScore {
		t.Errorf("final eval = %+v, want White mating", e)
	}
	if sum.Counts["b"][Blunder] != 1 || sum.Accuracy.White <= sum.Accuracy.Black {
		t.Errorf("summary = %+v", sum)
	}
}

func TestReviewRejectsIllegalMove(t *testing.T) {
	_, err := Run(context.Background(), []Analyzer{stockfish(t)}, nil, chess.StartFEN, []string{"e2e5"}, 4, Blitz, &collect{})
	if err == nil {
		t.Error("illegal move accepted")
	}
}
