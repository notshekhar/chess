package opening

import (
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

func play(t *testing.T, sans ...string) chess.Position {
	t.Helper()
	pos := chess.Start()
	for _, san := range sans {
		m, err := pos.ParseSAN(san)
		if err != nil {
			t.Fatalf("%s: %v", san, err)
		}
		pos = pos.MakeMove(m)
	}
	return pos
}

func TestNamesAKnownLine(t *testing.T) {
	o, ok := Lookup(play(t, "e4", "e5", "Nf3", "Nf6"))
	if !ok || o.ECO != "C42" || o.Name != "Petrov's Defense" {
		t.Errorf("Petrov reads %+v %v, want C42 Petrov's Defense", o, ok)
	}
}

// The same position by another move order is still the same opening.
func TestTranspositionIsBook(t *testing.T) {
	a, okA := Lookup(play(t, "d4", "Nf6", "c4", "e6"))
	b, okB := Lookup(play(t, "c4", "e6", "d4", "Nf6"))
	if !okA || !okB || a != b {
		t.Errorf("transposed lines read %+v and %+v", a, b)
	}
}

func TestOutOfBook(t *testing.T) {
	if o, ok := Lookup(play(t, "a4", "h5", "Ra3", "Rh6", "Rg3")); ok {
		t.Errorf("a made-up line read as book: %+v", o)
	}
}
