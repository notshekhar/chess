package game

import (
	"reflect"
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

const scholarsMate = `[White "A"]
[Black "B"]
[Result "1-0"]

1. e4 {[%clk 0:05:00]} e5 {[%clk 0:05:00]} 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7# 1-0`

func TestLoadReplaysPGN(t *testing.T) {
	g, err := Load(scholarsMate)
	if err != nil {
		t.Fatal(err)
	}
	if g.StartFEN != chess.StartFEN || len(g.Plies) != 7 || g.Result != "1-0" {
		t.Fatalf("start %q, %d plies, result %q", g.StartFEN, len(g.Plies), g.Result)
	}
	last := g.Plies[6]
	if last.SAN != "Qxf7#" || last.UCI != "h5f7" || !last.Check || !last.Mate {
		t.Errorf("last ply = %+v", last)
	}
	if g.Plies[0].Clock != 300 || g.Plies[2].Clock != -1 {
		t.Errorf("clocks = %d, %d", g.Plies[0].Clock, g.Plies[2].Clock)
	}
}

func TestLoadFENGivesEmptyGame(t *testing.T) {
	fen := "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
	g, err := Load(fen)
	if err != nil {
		t.Fatal(err)
	}
	if g.StartFEN != fen || len(g.Plies) != 0 {
		t.Errorf("game = %+v", g)
	}
}

func TestLoadNamesTheIllegalMove(t *testing.T) {
	_, err := Load("1. e4 e5 2. Ke3")
	if err == nil || !strings.HasPrefix(err.Error(), "game: move 2 (Ke3):") {
		t.Errorf("err = %v", err)
	}
}

func TestInspectStatuses(t *testing.T) {
	cases := map[string]Status{
		chess.StartFEN: Ongoing,
		"r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 0 4": Checkmate,
		"7k/5Q2/6K1/8/8/8/8/8 b - - 0 1":                                     Stalemate,
		"8/8/8/4k3/8/8/8/4K3 w - - 0 1":                                      Insufficient,
	}
	for fen, want := range cases {
		p, err := Inspect(fen, "")
		if err != nil {
			t.Fatal(err)
		}
		if p.Status != want {
			t.Errorf("%s: status %q, want %q", fen, p.Status, want)
		}
	}
	start, _ := Inspect(chess.StartFEN, "")
	if len(start.Legal) != 20 || start.Turn != "w" {
		t.Errorf("start: %d legal, turn %q", len(start.Legal), start.Turn)
	}
}

func TestPlayCastlesAndPromotes(t *testing.T) {
	ply, err := Play("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "e1g1")
	if err != nil || ply.SAN != "O-O" {
		t.Fatalf("castle = %+v, %v", ply, err)
	}
	ply, err = Play("8/P6k/8/8/8/8/8/K7 w - - 0 1", "a7a8q")
	if err != nil || ply.SAN != "a8=Q" {
		t.Fatalf("promotion = %+v, %v", ply, err)
	}
}

func TestSANLineStopsAtIllegalMove(t *testing.T) {
	got := SANLine(chess.StartFEN, []string{"e2e4", "e7e5", "e1e8", "g1f3"})
	if want := []string{"e4", "e5"}; !reflect.DeepEqual(got, want) {
		t.Errorf("got %v, want %v", got, want)
	}
}

func TestInspectNamesTheMovesThreat(t *testing.T) {
	before := "rnbqkbnr/ppp2ppp/8/1Q1pp3/8/8/PPPP1PPP/RNB1KBNR b KQkq - 0 1"
	ply, err := Play(before, "c8d7")
	if err != nil {
		t.Fatal(err)
	}
	p, err := Inspect(ply.FEN, before)
	if err != nil {
		t.Fatal(err)
	}
	if p.Threat == nil || *p.Threat != (Threat{From: "d7", To: "b5"}) {
		t.Errorf("threat = %+v", p.Threat)
	}
	if p, _ := Inspect(ply.FEN, ""); p.Threat != nil {
		t.Error("threat named without the previous position")
	}
}
