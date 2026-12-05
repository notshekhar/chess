package review

import (
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

// playLine runs a SAN line from the start and returns the position before and
// after the final move, plus the move itself.
func playLine(t *testing.T, sans ...string) (before, after chess.Position, m chess.Move) {
	t.Helper()
	pos := chess.Start()
	for i, san := range sans {
		mv, err := pos.ParseSAN(san)
		if err != nil {
			t.Fatalf("%s (move %d): %v", san, i+1, err)
		}
		if i == len(sans)-1 {
			before, m = pos, mv
			after = pos.MakeMove(mv)
			return
		}
		pos = pos.MakeMove(mv)
	}
	return
}

// The Fried Liver is the reference case the browser version was checked
// against: 6.Nxf7 gives up a knight for a pawn and must read as a sacrifice.
func TestMaterialGivenUpFriedLiver(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	got := MaterialGivenUp(&before, &after, m)
	if got < 1.5 {
		t.Errorf("Nxf7 gave up %.1f pawns, expected at least 1.5", got)
	}
}

func TestMaterialGivenUpPlainCapture(t *testing.T) {
	// 4.exd5 is an even pawn trade, not a sacrifice.
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5")
	if got := MaterialGivenUp(&before, &after, m); got >= 1.5 {
		t.Errorf("exd5 read as a sacrifice of %.1f pawns", got)
	}
}

func TestMaterialGivenUpDefendedPiece(t *testing.T) {
	// A knight taking a pawn on a square its own pawn defends is a trade, not a
	// sacrifice: the recapture wins the attacker straight back.
	before, err := chess.ParseFEN("4k3/8/2n5/4p3/3P4/5N2/8/4K3 w - - 0 1")
	if err != nil {
		t.Fatal(err)
	}
	m, err := before.ParseSAN("Nxe5")
	if err != nil {
		t.Fatal(err)
	}
	after := before.MakeMove(m)
	if got := MaterialGivenUp(&before, &after, m); got >= 1.5 {
		t.Errorf("Nxe5 into a defended square read as a sacrifice of %.1f pawns", got)
	}
}

// Nxe5 in the Four Knights really does drop a piece: nothing defends e5 for
// White, so this must read as material given up even though it wins a pawn.
func TestMaterialGivenUpUndefendedCapture(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Nc3", "Nf6", "Nxe5")
	if got := MaterialGivenUp(&before, &after, m); got < 1.5 {
		t.Errorf("Nxe5 gave up %.1f pawns, expected at least 1.5 (knight for a pawn)", got)
	}
}

func TestClassifyFriedLiverIsBrilliant(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	got := Classify(Input{
		Played:          m,
		Best:            m,
		HasBest:         true,
		Loss:            0,
		EvalBeforeMover: 120,
		EvalAfterMover:  150,
		Before:          &before,
		After:           &after,
	})
	if got != Brilliant {
		t.Errorf("Nxf7 classified %q, want brilliant", got)
	}
}

// A sacrifice made from a completely winning position is cleanup, not
// brilliance, and the eval guard must catch it.
func TestClassifyNotBrilliantWhenAlreadyWinning(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	got := Classify(Input{
		Played: m, Best: m, HasBest: true, Loss: 0,
		EvalBeforeMover: 900, // already winning easily
		EvalAfterMover:  950,
		Before:          &before, After: &after,
	})
	if got == Brilliant {
		t.Error("a sacrifice while already winning was called brilliant")
	}
}

func TestClassifyThresholds(t *testing.T) {
	// A quiet position where nothing is hanging, so only the loss matters.
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	base := Input{
		Played: m, Best: chess.NoMove, HasBest: false,
		EvalBeforeMover: 20, EvalAfterMover: 20,
		Before: &before, After: &after,
	}
	cases := []struct {
		loss float64
		want Class
	}{
		{5, Excellent}, {19, Excellent}, {20, Good}, {59, Good},
		{60, Inaccuracy}, {109, Inaccuracy}, {110, Mistake},
		{279, Mistake}, {280, Blunder}, {5000, Blunder},
	}
	for _, tc := range cases {
		in := base
		in.Loss = tc.loss
		if got := Classify(in); got != tc.want {
			t.Errorf("loss %.0f classified %q, want %q", tc.loss, got, tc.want)
		}
	}
}

func TestClassifyGreatNeedsAGap(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	in := Input{
		Played: m, Best: m, HasBest: true, Loss: 0,
		EvalBeforeMover: 20, EvalAfterMover: 20,
		Before: &before, After: &after,
	}
	if got := Classify(in); got != Best {
		t.Errorf("best move without a gap classified %q, want best", got)
	}
	in.HasGap, in.OnlyMoveGap = true, 200
	if got := Classify(in); got != Great {
		t.Errorf("only move classified %q, want great", got)
	}
}

// In a won position the runner-up is often far worse, so a big gap alone
// would call most of a winning player's moves great.
func TestClassifyNotGreatWhenAlreadyWinning(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	in := Input{
		Played: m, Best: m, HasBest: true, Loss: 0, HasGap: true, OnlyMoveGap: 400,
		EvalBeforeMover: 650, EvalAfterMover: 640,
		Before: &before, After: &after,
	}
	if got := Classify(in); got != Best {
		t.Errorf("best move while already winning classified %q, want best", got)
	}
}

// A flawless game has to be able to read 100%: the published accuracy curve
// tops out just below it, so zero loss needs its own answer.
func TestAccuracyReachesOneHundred(t *testing.T) {
	if got := MoveAccuracy(50, 50); got != 100 {
		t.Errorf("a move that loses nothing scored %.4f, want exactly 100", got)
	}
	if got := MoveAccuracy(50, 60); got != 100 {
		t.Errorf("a move that gains scored %.4f, want 100", got)
	}
	if got := MoveAccuracy(50, 20); got >= 60 {
		t.Errorf("a move giving away 30 win%% scored %.1f, expected a low score", got)
	}
}
