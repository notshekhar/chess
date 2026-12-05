package chess

import "testing"

// Perft counts leaf nodes at a fixed depth. It is the standard correctness
// check for move generation: every published count below is a known value.
func Perft(p *Position, depth int) uint64 {
	var l MoveList
	p.GenerateLegal(&l)
	if depth <= 1 {
		return uint64(l.n)
	}
	var total uint64
	for _, m := range l.Moves() {
		next := p.MakeMove(m)
		total += Perft(&next, depth-1)
	}
	return total
}

func TestPerft(t *testing.T) {
	cases := []struct {
		name   string
		fen    string
		counts []uint64 // index 0 is depth 1
	}{
		{
			"startpos", StartFEN,
			[]uint64{20, 400, 8902, 197281, 4865609},
		},
		{
			// Kiwipete: heavy on castling, pins and promotions.
			"kiwipete", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
			[]uint64{48, 2039, 97862, 4085603},
		},
		{
			// Position 3: rook endgame that punishes en passant mistakes.
			"position3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
			[]uint64{14, 191, 2812, 43238, 674624},
		},
		{
			"position4", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
			[]uint64{6, 264, 9467, 422333},
		},
		{
			"position4-mirrored", "r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1",
			[]uint64{6, 264, 9467, 422333},
		},
		{
			"position5", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
			[]uint64{44, 1486, 62379, 2103487},
		},
		{
			"position6", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10",
			[]uint64{46, 2079, 89890, 3894594},
		},
	}

	for _, tc := range cases {
		p, err := ParseFEN(tc.fen)
		if err != nil {
			t.Fatalf("%s: ParseFEN: %v", tc.name, err)
		}
		for i, want := range tc.counts {
			depth := i + 1
			if got := Perft(&p, depth); got != want {
				t.Errorf("%s: perft(%d) = %d, want %d", tc.name, depth, got, want)
			}
		}
	}
}

// TestZobristIncremental checks that the key maintained through MakeMove agrees
// with a key computed from scratch, including castling and en passant state.
func TestZobristIncremental(t *testing.T) {
	var walk func(p *Position, depth int)
	walk = func(p *Position, depth int) {
		fresh, err := ParseFEN(p.FEN())
		if err != nil {
			t.Fatalf("re-parsing own FEN %q: %v", p.FEN(), err)
		}
		if fresh.key != p.key {
			t.Fatalf("key drift at %q: incremental %#x, fresh %#x", p.FEN(), p.key, fresh.key)
		}
		if depth == 0 {
			return
		}
		for _, m := range p.LegalMoves() {
			next := p.MakeMove(m)
			walk(&next, depth-1)
		}
	}
	for _, fen := range []string{
		StartFEN,
		"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
		"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
	} {
		p, err := ParseFEN(fen)
		if err != nil {
			t.Fatal(err)
		}
		walk(&p, 3)
	}
}

func BenchmarkPerft(b *testing.B) {
	p := Start()
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		Perft(&p, 4)
	}
}
