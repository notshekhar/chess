package chess

import "testing"

func play(t *testing.T, fen string, sans ...string) (before, after Position) {
	t.Helper()
	pos, err := ParseFEN(fen)
	if err != nil {
		t.Fatal(err)
	}
	for _, san := range sans {
		m, err := pos.ParseSAN(san)
		if err != nil {
			t.Fatal(err)
		}
		before = pos
		pos = pos.MakeMove(m)
	}
	return before, pos
}

func TestWinnable(t *testing.T) {
	pos, _ := ParseFEN("4k3/8/2p5/3n4/4P3/8/8/4K3 w - - 0 1")
	d5, _ := ParseSquare("d5")
	e4, _ := ParseSquare("e4")
	if from, ok := pos.Winnable(d5, White); !ok || from != e4 {
		t.Errorf("pawn takes a defended knight: %v %v", from, ok)
	}
	pos, _ = ParseFEN("4k3/8/2p5/3p4/4P3/8/8/4K3 w - - 0 1")
	if _, ok := pos.Winnable(d5, White); ok {
		t.Error("a defended pawn taken by a pawn isn't a win")
	}
}

// ...Bd7 in the taketaketake game: the bishop now hits the queen on b5.
func TestNewThreatFromTheMove(t *testing.T) {
	before, after := play(t, "rnbqkbnr/ppp2ppp/8/1Q1pp3/8/8/PPPP1PPP/RNB1KBNR b KQkq - 0 1", "Bd7")
	th, ok := after.NewThreat(&before)
	if !ok || th.From.String() != "d7" || th.To.String() != "b5" {
		t.Errorf("threat = %v → %v (%v)", th.From, th.To, ok)
	}
}

func TestOldThreatIsNotNew(t *testing.T) {
	// The queen on b5 is already attacked by c6 before ...a6 is played.
	before, after := play(t, "rnbqkbnr/pp3ppp/2p5/1Q1pp3/8/8/PPPP1PPP/RNB1KBNR b KQkq - 0 1", "a6")
	if th, ok := after.NewThreat(&before); ok {
		t.Errorf("old threat reported as new: %v → %v", th.From, th.To)
	}
}

func TestNoThreatWhenInCheck(t *testing.T) {
	before, after := play(t, "4k3/8/8/1q6/8/8/8/3QK3 b - - 0 1", "Qb4+")
	if _, ok := after.NewThreat(&before); ok {
		t.Error("threat shown while the king is in check")
	}
}
