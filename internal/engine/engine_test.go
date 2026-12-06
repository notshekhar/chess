package engine

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/notshekhar/chess/internal/chess"
)

func startEngine(t *testing.T) *Engine {
	t.Helper()
	path, err := Find("")
	if err != nil {
		t.Skip("stockfish not installed:", err)
	}
	e, err := Start(path, 1, 16)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { e.Close() })
	return e
}

func TestNameComesFromHandshake(t *testing.T) {
	e := startEngine(t)
	if !strings.HasPrefix(e.Name(), "Stockfish") {
		t.Errorf("name = %q, want it to start with Stockfish", e.Name())
	}
}

func TestAnalyzeFindsMateInOne(t *testing.T) {
	e := startEngine(t)
	res, err := e.Analyze(context.Background(), "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", Options{Depth: 12, NewGame: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if res.Best != "a1a8" {
		t.Errorf("best = %q, want a1a8", res.Best)
	}
	if len(res.Lines) == 0 || res.Lines[0].Mate != 1 {
		t.Errorf("lines = %+v, want mate in 1", res.Lines)
	}
}

func TestMultiPVRanks(t *testing.T) {
	e := startEngine(t)
	res, err := e.Analyze(context.Background(), chess.StartFEN, Options{Depth: 12, MultiPV: 3, NewGame: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Lines) != 3 {
		t.Fatalf("got %d lines, want 3", len(res.Lines))
	}
	for i, l := range res.Lines {
		if l.Rank != i+1 || len(l.PV) == 0 {
			t.Errorf("line %d: rank %d, pv %v", i, l.Rank, l.PV)
		}
	}
}

// A cancelled infinite search must drain its bestmove, or the next search
// would read the old one.
func TestCancelLeavesEngineClean(t *testing.T) {
	e := startEngine(t)
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	if _, err := e.Analyze(ctx, chess.StartFEN, Options{}, nil); err == nil {
		t.Fatal("infinite search returned without being cancelled")
	}
	res, err := e.Analyze(context.Background(), "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", Options{Depth: 10}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if res.Best != "a1a8" {
		t.Errorf("after cancel, best = %q, want a1a8", res.Best)
	}
}

// Close asks Stockfish to quit and it does, well inside the kill timer:
// quitting the app waits on every engine, so a lost "quit" costs seconds each.
func TestCloseQuitsWithoutTheKillTimer(t *testing.T) {
	e := startEngine(t)
	start := time.Now()
	e.Close()
	if took := time.Since(start); took > closeGrace/2 {
		t.Errorf("Close took %v; Stockfish never got quit and waited for the kill", took)
	}
}
