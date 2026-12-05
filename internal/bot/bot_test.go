package bot

import (
	"context"
	"math/rand/v2"
	"testing"
	"time"

	"github.com/notshekhar/chess/internal/engine"
)

// fakeSearcher answers every search with fixed lines and records the options.
type fakeSearcher struct {
	lines []engine.Line
	got   engine.Options
}

func (f *fakeSearcher) Analyze(_ context.Context, _ string, opts engine.Options, _ func(engine.Line)) (*engine.Result, error) {
	f.got = opts
	return &engine.Result{Best: f.lines[0].PV[0], Lines: f.lines}, nil
}

const start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

var legal = []string{"e2e4", "d2d4", "g1f3", "a2a3"}

func lines() []engine.Line {
	return []engine.Line{
		{Rank: 1, Score: 40, PV: []string{"e2e4"}},
		{Rank: 2, Score: 30, PV: []string{"d2d4"}},
		{Rank: 3, Score: -300, PV: []string{"a2a3"}},
	}
}

func TestStrongBotsUseStockfishsOwnRating(t *testing.T) {
	l, _ := Find("expert")
	f := &fakeSearcher{lines: lines()}
	move, err := Move(context.Background(), f, l, start, legal, rand.New(rand.NewPCG(1, 2)))
	if err != nil || move != "e2e4" {
		t.Fatalf("move = %q, %v", move, err)
	}
	if f.got.LimitElo != 1700 || f.got.MultiPV > 1 {
		t.Errorf("options = %+v, want UCI_Elo 1700 and one line", f.got)
	}
}

func TestWeakBotsSometimesPickWorseMovesStrongOnesRarely(t *testing.T) {
	worse := func(id string) int {
		l, _ := Find(id)
		rng := rand.New(rand.NewPCG(7, 9))
		n := 0
		for range 2000 {
			move, err := Move(context.Background(), &fakeSearcher{lines: lines()}, l, start, legal, rng)
			if err != nil {
				t.Fatal(err)
			}
			if move == "a2a3" || move == "g1f3" {
				n++
			}
		}
		return n
	}
	pebble, tactician := worse("pebble"), worse("tactician")
	if pebble < 300 {
		t.Errorf("Pebble picked a bad move %d/2000 times; it should blunder often", pebble)
	}
	if tactician > pebble/5 {
		t.Errorf("Tactician picked a bad move %d/2000 times vs Pebble's %d; it should be far steadier", tactician, pebble)
	}
}

func TestMateCountsAsTheBestScore(t *testing.T) {
	mate := []engine.Line{{Score: 900, PV: []string{"a"}}, {Mate: 2, PV: []string{"b"}}}
	if got := sample(mate, 1, rand.New(rand.NewPCG(1, 1)), "x"); got != "b" {
		t.Errorf("picked %q, want the mate", got)
	}
}

func TestLevelsClimbInRating(t *testing.T) {
	for i := 1; i < len(Levels); i++ {
		if Levels[i].Rating <= Levels[i-1].Rating {
			t.Errorf("%s (%d) is not above %s (%d)", Levels[i].Name, Levels[i].Rating, Levels[i-1].Name, Levels[i-1].Rating)
		}
	}
}

func TestThinkTimesVaryAndCanOutlastTheClock(t *testing.T) {
	rng := rand.New(rand.NewPCG(3, 4))
	base := 3 * time.Minute
	var shortest, longest time.Duration = time.Hour, 0
	var total time.Duration
	for move := 1; move <= 60; move++ {
		d := ThinkTime(base, 0, move, rng)
		shortest, longest = min(shortest, d), max(longest, d)
		total += d
	}
	if shortest < minThink {
		t.Errorf("shortest think %v is under the %v floor", shortest, minThink)
	}
	if longest < 3*shortest {
		t.Errorf("think times barely vary: %v to %v", shortest, longest)
	}
	if total < base {
		t.Errorf("60 moves took %v of a %v clock; a long game should be able to flag", total, base)
	}
}
