package review

import (
	"context"
	"hash/fnv"
	"math/rand/v2"
	"reflect"
	"sync/atomic"
	"testing"
	"time"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
)

// fakeEngine answers each position the same way every time, after a random
// pause so searches finish out of order, and fails the test if it's ever
// asked two things at once (a real Stockfish process can't be).
type fakeEngine struct {
	t        *testing.T
	busy     atomic.Bool
	searches atomic.Int64
}

func (f *fakeEngine) Analyze(_ context.Context, fen string, _ engine.Options, _ func(engine.Line)) (*engine.Result, error) {
	if !f.busy.CompareAndSwap(false, true) {
		f.t.Error("one engine was given two searches at once")
	}
	defer f.busy.Store(false)
	f.searches.Add(1)
	time.Sleep(time.Duration(rand.IntN(3)) * time.Millisecond)
	pos, err := chess.ParseFEN(fen)
	if err != nil {
		return nil, err
	}
	h := fnv.New32a()
	h.Write([]byte(fen))
	score := int(h.Sum32()%200) - 100
	best := pos.LegalMoves()[0].String()
	return &engine.Result{Best: best, Lines: []engine.Line{
		{Rank: 1, Score: score, PV: []string{best}},
		{Rank: 2, Score: score - 40, PV: []string{best}},
	}}, nil
}

func fakes(t *testing.T, n int) []Analyzer {
	pool := make([]Analyzer, n)
	for i := range pool {
		pool[i] = &fakeEngine{t: t}
	}
	return pool
}

// Several engines give exactly what one does, reported in game order.
func TestParallelReviewMatchesOneEngine(t *testing.T) {
	moves := []string{"e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5a4", "g8f6", "e1g1", "f8e7",
		"f1e1", "b7b5", "a4b3", "d7d6", "c2c3", "e8g8", "h2h3", "c6b8", "d2d4", "b8d7"}
	var one, many collect
	sumOne, err := Run(context.Background(), fakes(t, 1), nil, chess.StartFEN, moves, 10, Blitz, &one)
	if err != nil {
		t.Fatal(err)
	}
	sumMany, err := Run(context.Background(), fakes(t, 4), nil, chess.StartFEN, moves, 10, Blitz, &many)
	if err != nil {
		t.Fatal(err)
	}
	for i, p := range many.positions {
		if p.Index != i {
			t.Fatalf("position %d reported as index %d", i, p.Index)
		}
	}
	if !reflect.DeepEqual(one, many) || !reflect.DeepEqual(sumOne, sumMany) {
		t.Error("four engines reviewed the game differently from one")
	}
}

// A live game reviewed again after two more moves only searches those two
// positions, and reports exactly what a fresh review would.
func TestMemoSearchesOnlyNewPositions(t *testing.T) {
	moves := []string{"e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5a4", "g8f6"}
	engines := fakes(t, 2)
	searches := func() int64 {
		var n int64
		for _, e := range engines {
			n += e.(*fakeEngine).searches.Load()
		}
		return n
	}
	memo := NewMemo()
	if _, err := Run(context.Background(), engines, memo, chess.StartFEN, moves[:6], 10, Blitz, &collect{}); err != nil {
		t.Fatal(err)
	}
	before := searches()
	var again, fresh collect
	sumAgain, err := Run(context.Background(), engines, memo, chess.StartFEN, moves, 10, Blitz, &again)
	if err != nil {
		t.Fatal(err)
	}
	if got := searches() - before; got != 2 {
		t.Errorf("the grown game took %d new searches, want 2", got)
	}
	sumFresh, err := Run(context.Background(), fakes(t, 2), nil, chess.StartFEN, moves, 10, Blitz, &fresh)
	if err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(again, fresh) || !reflect.DeepEqual(sumAgain, sumFresh) {
		t.Error("a review from the memo differs from a fresh one")
	}
}
