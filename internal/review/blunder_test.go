package review

import (
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
)

// Chess.com's blunders "lose material or the game": a big drop in winning
// chances that costs neither is a mistake.
func TestBlunderNeedsMaterialOrMate(t *testing.T) {
	in := Input{Lost: 30}
	if got := Classify(in); got != Mistake {
		t.Errorf("a 30%% drop costing nothing is %s, want mistake", got)
	}
	in.LosesMaterial = true
	if got := Classify(in); got != Blunder {
		t.Errorf("a 30%% drop that loses material is %s, want blunder", got)
	}
}

// 3.Qh5?? walks the queen onto the knight's square; 3.a3 costs nothing.
func TestLosesMaterialOrGame(t *testing.T) {
	fen := "rnbqkb1r/pppp1ppp/5n2/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 2 3"
	before, after, _ := step(t, fen, "Qh5", []string{"f6h5"}, 0, 0)
	before.pv = []string{"g1f3", "b8c6"}
	if !losesMaterialOrGame(before, after) {
		t.Error("Qh5?? Nxh5 doesn't lose material")
	}
	before, after, _ = step(t, fen, "a3", []string{"b8c6"}, 0, 0)
	before.pv = []string{"g1f3", "b8c6"}
	if losesMaterialOrGame(before, after) {
		t.Error("a3 called losing material")
	}
	after.moverEval = engine.MateScore - 3
	if !losesMaterialOrGame(before, after) {
		t.Error("walking into mate doesn't lose the game")
	}
}

// The only legal move is forced.
func TestOnlyLegalMoveIsForced(t *testing.T) {
	before, after, m := step(t, "7k/8/8/8/8/8/6q1/7K w - - 0 1", "Kxg2", nil, 0, 0)
	before.best, before.hasBest = m, true
	got := verdict(before, after, m, chess.NoMove, nil, 0, 0)
	if got.Class != Forced {
		t.Errorf("Kxg2, the only move, is %s, want forced", got.Class)
	}
}

// 1.e4 is theory: it keeps its grade and carries the opening's name.
func TestBookMovesKeepTheirGrade(t *testing.T) {
	before, after, m := step(t, chess.StartFEN, "e4", nil, 30, -30)
	before.best, before.hasBest = m, true
	got := verdict(before, after, m, chess.NoMove, nil, 0, 0)
	if got.Class != Best || !strings.Contains(got.Opening, "King's Pawn") {
		t.Errorf("1.e4 is %s in %q, want best in the King's Pawn opening", got.Class, got.Opening)
	}
}
