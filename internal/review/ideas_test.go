package review

import (
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

// step plays san from fen and returns the before/after searches explain needs,
// with the opponent's punishing line (pv) and both evals from the mover's view.
func step(t *testing.T, fen, san string, pv []string, evalBefore, evalAfterOpponent float64) (searched, searched, chess.Move) {
	t.Helper()
	pos, err := chess.ParseFEN(fen)
	if err != nil {
		t.Fatal(err)
	}
	m, err := pos.ParseSAN(san)
	if err != nil {
		t.Fatal(err)
	}
	next := pos.MakeMove(m)
	return searched{pos: pos, moverEval: evalBefore}, searched{pos: next, moverEval: evalAfterOpponent, pv: pv}, m
}

func TestIdeasForGoodMoves(t *testing.T) {
	cases := []struct {
		name, fen, san string
		want           string
	}{
		{"centre pawn", chess.StartFEN, "e4", "fight for the centre with e4"},
		{"development", "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2", "Nf3", "develop your knight to f3"},
		{"fianchetto pawn", chess.StartFEN, "g3", "fianchetto"},
		{"castling", "r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4", "O-O", "castle"},
		{"winning a piece", "4k3/8/8/3n4/8/8/8/3RK3 w - - 0 30", "Rxd5", "win a knight"},
		{"even trade", "4k3/2p5/3n4/8/4N3/8/8/4K3 w - - 0 30", "Nxd6+", "trade knights"},
		{"saving a piece", "4k3/8/8/3p4/4N3/8/8/4K3 w - - 0 30", "Nc3", "out of danger"},
		{"checkmate", "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 30", "Ra8#", "Checkmate"},
	}
	for _, c := range cases {
		before, after, m := step(t, c.fen, c.san, nil, 20, -20)
		got := explain(before, after, m, nil, Good).Text
		if c.want != "" && !strings.Contains(got, c.want) {
			t.Errorf("%s: %q, want it to mention %q", c.name, got, c.want)
		}
	}
}

func TestNewAttackNamesTheTarget(t *testing.T) {
	before, after, m := step(t, "4k3/8/8/3q4/8/8/8/1N2K3 w - - 0 30", "Nc3", nil, 20, -20)
	if got := explain(before, after, m, nil, Good).Text; got != "Your knight now attacks the queen on d5." {
		t.Errorf("got %q", got)
	}
}

// 1...Nf6?? in the scholar's mate line allows Qxf7#.
func TestMistakeAllowingMate(t *testing.T) {
	fen := "r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3"
	before, after, m := step(t, fen, "Nf6", []string{"h5f7"}, -50, 31999)
	before.best, before.hasBest = mustUCI(t, before.pos, "g7g6"), true
	idea := explain(before, after, m, nil, Blunder)
	if idea.Text != "This allows mate in 1. g6 was better." || idea.Better != "g7g6" || len(idea.Line) != 1 {
		t.Errorf("idea = %+v", idea)
	}
}

func TestMistakeLosingAPiece(t *testing.T) {
	// The knight steps where a pawn takes it, and nothing takes back.
	before, after, m := step(t, "4k3/8/8/4p3/8/8/4N3/4K3 w - - 0 30", "Nf4", []string{"e5f4"}, 0, 300)
	if got := explain(before, after, m, nil, Mistake).Text; !strings.HasPrefix(got, "This loses your knight on f4.") {
		t.Errorf("got %q", got)
	}
}

func TestEvenTradeInsideALineIsNotALoss(t *testing.T) {
	// Black's knight takes and the rook takes back: knight for knight, no loss.
	before, after, m := step(t, "4k3/8/8/3n4/8/8/4N3/4KR2 w - - 0 30", "Nf4", []string{"d5f4", "f1f4"}, 0, 150)
	if got := explain(before, after, m, nil, Inaccuracy).Text; strings.Contains(got, "loses") {
		t.Errorf("got %q", got)
	}
}

func TestRecaptureReadsAsTakingBack(t *testing.T) {
	// 4...Bxf3 5.Qxf3 in the Opera Game.
	fen := "rn1qkbnr/ppp2ppp/3p4/4P3/8/5b2/PPP2PPP/RNBQKB1R w KQkq - 0 5"
	before, after, m := step(t, fen, "Qxf3", nil, 0, 0)
	earlier, _ := chess.ParseFEN("rn1qkbnr/ppp2ppp/3p4/4P3/6b1/5N2/PPP2PPP/RNBQKB1R b KQkq - 0 4")
	if got := explain(before, after, m, &earlier, Best).Text; got != "You take back the bishop." {
		t.Errorf("got %q", got)
	}
}

// In the Fried Liver, 6...Kxf7 takes back and 7...Ke6 answers check: both obvious,
// so neither can be great however bad the alternatives are.
func TestObviousMovesAreNotGreat(t *testing.T) {
	earlier, _ := chess.ParseFEN("r1bqkb1r/ppp2ppp/2n5/3np1N1/2B5/8/PPPP1PPP/RNBQK2R w KQkq - 0 6")
	before, after, m := step(t, "r1bqkb1r/ppp2Npp/2n5/3np3/2B5/8/PPPP1PPP/RNBQK2R b KQkq - 0 6", "Kxf7", nil, 0, 0)
	nxf7 := mustUCI(t, earlier, "g5f7")
	if !obvious(&before.pos, &after.pos, m, nxf7, &earlier) {
		t.Error("Kxf7 taking the knight that just captured isn't obvious")
	}
	before, after, m = step(t, "r1bq1b1r/ppp2kpp/2n5/3np3/2B5/5Q2/PPPP1PPP/RNB1K2R b KQ - 1 7", "Ke6", nil, 0, 0)
	if !obvious(&before.pos, &after.pos, m, chess.NoMove, nil) {
		t.Error("Ke6 out of check isn't obvious")
	}
	before, after, m = step(t, chess.StartFEN, "e4", nil, 0, 0)
	if obvious(&before.pos, &after.pos, m, chess.NoMove, nil) {
		t.Error("1.e4 called obvious")
	}
}

func mustUCI(t *testing.T, pos chess.Position, uci string) chess.Move {
	t.Helper()
	m, err := pos.ParseUCI(uci)
	if err != nil {
		t.Fatal(err)
	}
	return m
}
