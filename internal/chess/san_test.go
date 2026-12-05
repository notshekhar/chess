package chess

import "testing"

// TestSANRoundTrip walks the game tree and checks that every generated move
// renders to SAN that parses back to exactly the same move. Ambiguous
// disambiguation shows up here immediately.
func TestSANRoundTrip(t *testing.T) {
	var walk func(p *Position, depth int)
	walk = func(p *Position, depth int) {
		if depth == 0 {
			return
		}
		for _, m := range p.LegalMoves() {
			san := p.SAN(m)
			got, err := p.ParseSAN(san)
			if err != nil {
				t.Fatalf("SAN %q from %s: %v", san, p.FEN(), err)
			}
			if got != m {
				t.Fatalf("SAN %q from %s round-tripped to %s, want %s",
					san, p.FEN(), got, m)
			}
			if uci, err := p.ParseUCI(m.String()); err != nil || uci != m {
				t.Fatalf("UCI %q from %s: got %s err %v", m.String(), p.FEN(), uci, err)
			}
			next := p.MakeMove(m)
			walk(&next, depth-1)
		}
	}
	for _, fen := range []string{
		StartFEN,
		"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
		"rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
		// Three knights that can all reach d2, forcing full file+rank hints.
		"8/8/8/8/8/8/1N1N4/kN2K3 w - - 0 1",
	} {
		p, err := ParseFEN(fen)
		if err != nil {
			t.Fatal(err)
		}
		walk(&p, 3)
	}
}

func TestSANSpecifics(t *testing.T) {
	cases := []struct{ fen, san, want string }{
		{StartFEN, "e4", "e2e4"},
		{StartFEN, "Nf3", "g1f3"},
		{"r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "O-O", "e1g1"},
		{"r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "O-O-O", "e1c1"},
		{"r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1", "0-0", "e8g8"},
		{"8/P7/8/8/8/8/8/K6k w - - 0 1", "a8=Q", "a7a8q"},
		{"8/P7/8/8/8/8/8/K6k w - - 0 1", "a8=N+", "a7a8n"},
		// En passant: black has just played d7-d5.
		{"rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3", "exd6", "e5d6"},
		// Two rooks on the same file need a rank hint.
		{"R6R/8/8/8/8/8/8/K6k w - - 0 1", "Rad8", "a8d8"},
		{"7R/8/8/8/8/8/8/K5kR w - - 0 1", "R8h7", "h8h7"},
	}
	for _, tc := range cases {
		p, err := ParseFEN(tc.fen)
		if err != nil {
			t.Fatalf("%s: %v", tc.fen, err)
		}
		m, err := p.ParseSAN(tc.san)
		if err != nil {
			t.Errorf("ParseSAN(%q) in %s: %v", tc.san, tc.fen, err)
			continue
		}
		if m.String() != tc.want {
			t.Errorf("ParseSAN(%q) = %s, want %s", tc.san, m, tc.want)
		}
	}
}

func TestSANSuffixesIgnored(t *testing.T) {
	p := Start()
	for _, s := range []string{"e4", "e4!", "e4?", "e4!?", "e4?!", "e4!!", "e4??"} {
		m, err := p.ParseSAN(s)
		if err != nil || m.String() != "e2e4" {
			t.Errorf("ParseSAN(%q) = %s, %v", s, m, err)
		}
	}
}

// TestEnPassantNormalisation pins down the rule that keeps book keys stable:
// the en passant square survives only when a pawn can really capture on it.
func TestEnPassantNormalisation(t *testing.T) {
	// After 1.e4 there is no black pawn in position to capture on e3.
	p := Start()
	m, _ := p.ParseSAN("e4")
	after := p.MakeMove(m)
	if after.EnPassant() != NoSquare {
		t.Errorf("e4 recorded en passant %s, want none", after.EnPassant())
	}

	// 1.e4 d5 2.e5 f5 does leave a real en passant capture on f6.
	for _, san := range []string{"d5", "e5", "f5"} {
		mv, err := after.ParseSAN(san)
		if err != nil {
			t.Fatalf("%s: %v", san, err)
		}
		after = after.MakeMove(mv)
	}
	if got := after.EnPassant().String(); got != "f6" {
		t.Errorf("en passant square = %s, want f6", got)
	}

	// A FEN claiming an impossible en passant square must be normalised away,
	// so it hashes the same as the identical position without it.
	withEP, err := ParseFEN("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1")
	if err != nil {
		t.Fatal(err)
	}
	withoutEP, err := ParseFEN("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
	if err != nil {
		t.Fatal(err)
	}
	if withEP.Key() != withoutEP.Key() {
		t.Error("uncapturable en passant square changed the Zobrist key")
	}
}
