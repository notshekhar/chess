package puzzle

import (
	"testing"

	"github.com/notshekhar/chess/internal/chess"
)

// Every shipped puzzle must play through: a bad line would leave the
// player stuck on a move the board refuses.
func TestShippedPuzzlesArePlayable(t *testing.T) {
	set, err := Shipped()
	if err != nil {
		t.Fatal(err)
	}
	if set.Len() < 1000 {
		t.Fatalf("only %d puzzles shipped", set.Len())
	}
	for _, p := range set.All() {
		pos, err := chess.ParseFEN(p.FEN)
		if err != nil {
			t.Fatalf("%s: %v", p.ID, err)
		}
		if len(p.Moves) < 2 || len(p.Moves)%2 != 0 {
			t.Fatalf("%s: want the opponent's move plus whole move pairs, got %d moves", p.ID, len(p.Moves))
		}
		for _, uci := range p.Moves {
			m, err := pos.ParseUCI(uci)
			if err != nil {
				t.Fatalf("%s: %s: %v", p.ID, uci, err)
			}
			pos = pos.MakeMove(m)
		}
	}
}

func TestNextStaysNearTheRatingAndSkipsSeen(t *testing.T) {
	set := testSet()
	first := func(int) int { return 0 }

	got, err := set.Next(Query{Rating: 1500}, first)
	if err != nil || got.ID != "c" {
		t.Fatalf("near 1500: got %q, %v", got.ID, err)
	}
	got, _ = set.Next(Query{Rating: 1500, Seen: []string{"c"}}, first)
	if got.ID != "d" {
		t.Fatalf("with c seen: got %q, want d", got.ID)
	}
	got, _ = set.Next(Query{Rating: 1500, Seen: []string{"a", "b", "c", "d", "e"}}, first)
	if got.ID != "c" {
		t.Fatalf("all seen: got %q, want a repeat near the rating", got.ID)
	}
}

func TestNextWidensForARareTheme(t *testing.T) {
	got, err := testSet().Next(Query{Rating: 600, Theme: "skewer"}, func(int) int { return 0 })
	if err != nil || got.ID != "e" {
		t.Fatalf("got %q, %v; want the only skewer, far above 600", got.ID, err)
	}
	if _, err := testSet().Next(Query{Rating: 600, Theme: "nope"}, func(int) int { return 0 }); err == nil {
		t.Fatal("a theme no puzzle has should be an error")
	}
}

func TestDailyIsStablePerDay(t *testing.T) {
	set, _ := Shipped()
	a, b := set.Daily("2026-12-05"), set.Daily("2026-12-05")
	if a.ID != b.ID {
		t.Fatalf("same day, different puzzles: %s %s", a.ID, b.ID)
	}
	if a.Rating < dailyLow || a.Rating > dailyHigh {
		t.Fatalf("daily rated %d, outside %d–%d", a.Rating, dailyLow, dailyHigh)
	}
}

func testSet() *Set {
	set, err := Parse("e\tF\tm1 m2\t2400\tskewer\n" +
		"a\tF\tm1 m2\t800\tfork\n" +
		"c\tF\tm1 m2\t1500\tfork pin\n" +
		"b\tF\tm1 m2\t1100\tmateIn1\n" +
		"d\tF\tm1 m2\t1560\tpin\n")
	if err != nil {
		panic(err)
	}
	return set
}

func TestByIDFindsAPlayedPuzzle(t *testing.T) {
	set, _ := Shipped()
	want := set.All()[len(set.All())/2]
	got, err := set.ByID(want.ID)
	if err != nil || got.ID != want.ID || got.FEN != want.FEN {
		t.Fatalf("ByID(%s) = %+v, %v", want.ID, got, err)
	}
	if _, err := set.ByID("nope"); err == nil {
		t.Fatal("an unknown id should be an error")
	}
}
