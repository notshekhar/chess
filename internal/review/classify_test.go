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
		Played: m, Best: m, HasBest: true,
		EvalBeforeMover: 120, EvalAfterMover: 150,
		Before: &before, After: &after,
	})
	if got != Brilliant {
		t.Errorf("Nxf7 classified %q, want brilliant", got)
	}
}

// Chess.com's brilliants are the engine's own move, never a near-best one.
func TestBrilliantMustBeTheEnginesMove(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	other, _ := before.ParseSAN("d4")
	got := Classify(Input{
		Played: m, Best: other, HasBest: true, Lost: 1,
		EvalBeforeMover: 120, EvalAfterMover: 110,
		Before: &before, After: &after,
	})
	if got == Brilliant {
		t.Error("a sacrifice that wasn't the engine's move was called brilliant")
	}
}

// A sacrifice you didn't need, because the next-best move kept you winning
// easily, is cleanup, not brilliance.
func TestClassifyNotBrilliantWhenAlreadyWinning(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	got := Classify(Input{
		Played: m, Best: m, HasBest: true, HasGap: true, OnlyMoveGap: 100,
		EvalBeforeMover: 900, // the second-best move still keeps +8
		EvalAfterMover:  950,
		Before:          &before, After: &after,
	})
	if got == Brilliant {
		t.Error("a sacrifice while already winning was called brilliant")
	}
}

// A sacrifice that leaves you worse is just a bad trade.
func TestBrilliantNotWhenWorseAfter(t *testing.T) {
	before, after, m := playLine(t,
		"e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Nxd5", "Nxf7")
	got := Classify(Input{
		Played: m, Best: m, HasBest: true,
		EvalBeforeMover: -40, EvalAfterMover: -120,
		Before: &before, After: &after,
	})
	if got == Brilliant {
		t.Error("a sacrifice that leaves the mover worse was called brilliant")
	}
}

// A quiet move can be the sacrifice: Ne5 here steps out of the bishop's way
// and leaves the rook on d1 to it. Looking only at the square the piece
// moved to misses it (the move the old rule called "best").
func TestBrilliantQuietOfferElsewhere(t *testing.T) {
	before, err := chess.ParseFEN("6k1/5ppp/8/7b/8/5N2/5PPP/3R2K1 w - - 0 1")
	if err != nil {
		t.Fatal(err)
	}
	m, err := before.ParseSAN("Ne5")
	if err != nil {
		t.Fatal(err)
	}
	after := before.MakeMove(m)
	if !offersMaterial(&before, &after, m) {
		t.Fatal("leaving the rook to the knight wasn't seen as an offer")
	}
}

// A piece already hanging and simply left there is not a new offer.
func TestOfferMustBeNew(t *testing.T) {
	before, err := chess.ParseFEN("6k1/5ppp/8/8/8/4n3/5PPP/3R2K1 w - - 0 1")
	if err != nil {
		t.Fatal(err)
	}
	m, err := before.ParseSAN("h3")
	if err != nil {
		t.Fatal(err)
	}
	after := before.MakeMove(m)
	if offersMaterial(&before, &after, m) {
		t.Error("a rook that was already hanging read as a new sacrifice")
	}
}

// Getting out of check and promoting are moves you'd play anyway.
func TestBrilliantNotForcedMoves(t *testing.T) {
	before, err := chess.ParseFEN("4k3/1P6/8/8/8/8/8/4K2r w - - 0 1")
	if err != nil {
		t.Fatal(err)
	}
	m, _ := before.ParseSAN("Kd2")
	after := before.MakeMove(m)
	in := Input{Played: m, Best: m, HasBest: true, EvalBeforeMover: 0, EvalAfterMover: 0, Before: &before, After: &after}
	if Classify(in) == Brilliant {
		t.Error("escaping check was called brilliant")
	}
}

func TestClassifyThresholds(t *testing.T) {
	// A quiet position where nothing is hanging, so only the loss matters.
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	base := Input{
		Played: m, Best: chess.NoMove, HasBest: false,
		EvalBeforeMover: 20, EvalAfterMover: 20,
		LosesMaterial: true, // blunder needs it (blunder_test.go)
		Before:        &before, After: &after,
	}
	// Chess.com's expected-points bands, as win-%.
	cases := []struct {
		lost float64
		want Class
	}{
		{0.5, Excellent}, {1.9, Excellent}, {2, Good}, {4.9, Good},
		{5, Inaccuracy}, {9.9, Inaccuracy}, {10, Mistake},
		{19.9, Mistake}, {20, Blunder}, {80, Blunder},
	}
	for _, tc := range cases {
		in := base
		in.Lost = tc.lost
		if got := Classify(in); got != tc.want {
			t.Errorf("lost %.1f%% classified %q, want %q", tc.lost, got, tc.want)
		}
	}
}

// A pawn's slip at +6 barely moves the winning chances, so it isn't the
// mistake it would be at 0.00: grading by win-% sees the difference.
func TestLossDependsOnHowWinningYouAre(t *testing.T) {
	if got := byLoss(winLost(600, 500)); got != Good {
		t.Errorf("a pawn dropped at +6 graded %q, want good", got)
	}
	if got := byLoss(winLost(0, -100)); got != Inaccuracy {
		t.Errorf("a pawn dropped at 0.00 graded %q, want inaccuracy", got)
	}
}

func TestClassifyGreatNeedsAGap(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	in := Input{
		Played: m, Best: m, HasBest: true,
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
	in.OnlyMoveGap = 15
	if got := Classify(in); got != Best {
		t.Errorf("a small gap classified %q, want best", got)
	}
}

// Taking a hanging pawn back (4...Nxe4 in the Petrov) is easy to find, so
// it's never great, however much worse the alternatives are.
func TestGreatNotForTakingFreeMaterial(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nf6", "Nxe5", "d6", "Nf3", "Nxe4")
	in := Input{
		Played: m, Best: m, HasBest: true, HasGap: true, OnlyMoveGap: 120,
		EvalBeforeMover: -30, EvalAfterMover: -27,
		Before: &before, After: &after,
	}
	if got := Classify(in); got != Best {
		t.Errorf("taking a free pawn classified %q, want best", got)
	}
}

// Far ahead, the win-% curve is flat: a runner-up that keeps you clearly
// winning makes the move merely best, one that throws half of it away makes
// it great (Chess.com's 11...e4 in seyonmaran–notshekhar: +7.9, next +3.7).
func TestGreatWhenFarAheadNeedsARealOnlyMove(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	in := Input{
		Played: m, Best: m, HasBest: true, HasGap: true, OnlyMoveGap: 400,
		EvalBeforeMover: 1200, EvalAfterMover: 1190,
		Before: &before, After: &after,
	}
	if got := Classify(in); got != Best {
		t.Errorf("+12 with a +8 runner-up classified %q, want best", got)
	}
	in.EvalBeforeMover, in.EvalAfterMover, in.OnlyMoveGap = 788, 780, 415
	if got := Classify(in); got != Great {
		t.Errorf("+7.9 with a +3.7 runner-up classified %q, want great", got)
	}
}

// The opponent blundered into a winning position for you, and you gave it
// back: Chess.com calls that a miss, not just a mistake.
func TestMissAfterTheOpponentsMistake(t *testing.T) {
	before, after, m := playLine(t, "e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4")
	in := Input{
		Played: m, Best: chess.NoMove, HasBest: false,
		Lost: 25, OpponentLost: 30, LosesMaterial: true,
		EvalBeforeMover: 400, EvalAfterMover: 0,
		Before: &before, After: &after,
	}
	if got := Classify(in); got != Miss {
		t.Errorf("letting a won position go classified %q, want miss", got)
	}
	in.OpponentLost = 0
	if got := Classify(in); got != Blunder {
		t.Errorf("without the opponent's mistake classified %q, want blunder", got)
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
