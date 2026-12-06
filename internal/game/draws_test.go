package game

import (
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

// Knights out and back twice: the start position stands a third time.
func TestThreefoldRepetition(t *testing.T) {
	fen := chess.StartFEN
	var history []string
	for _, uci := range []string{"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"} {
		history = append(history, fen)
		ply, err := Play(fen, uci)
		if err != nil {
			t.Fatal(err)
		}
		fen = ply.FEN
	}
	p, err := InspectGame(fen, "", history)
	if err != nil {
		t.Fatal(err)
	}
	if p.Status != Repetition {
		t.Errorf("third time at the start: %q, want repetition", p.Status)
	}
	if p, _ := InspectGame(fen, "", history[:4]); p.Status != Ongoing {
		t.Errorf("second time at the start: %q, want ongoing", p.Status)
	}
}

func TestFiftyMoveRule(t *testing.T) {
	p, err := InspectGame("8/8/4k3/8/8/4K3/4R3/8 w - - 100 80", "", nil)
	if err != nil {
		t.Fatal(err)
	}
	if p.Status != FiftyMoves {
		t.Errorf("halfmove clock 100: %q, want fifty", p.Status)
	}
	if p, _ := InspectGame("8/8/4k3/8/8/4K3/4R3/8 w - - 99 80", "", nil); p.Status != Ongoing {
		t.Errorf("halfmove clock 99: %q, want ongoing", p.Status)
	}
}

// A mate on the board wins over a repetition.
func TestMateBeatsRepetition(t *testing.T) {
	mate := "r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 0 4"
	if p, _ := InspectGame(mate, "", []string{mate, mate}); p.Status != Checkmate {
		t.Errorf("mate repeated: %q, want checkmate", p.Status)
	}
}
