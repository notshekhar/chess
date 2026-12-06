package bot

import (
	"testing"

	"github.com/notshekhar/chess/internal/engine"
)

func TestBotTakesADrawOnlyWhenLevel(t *testing.T) {
	cases := []struct {
		line engine.Line
		want bool
	}{
		{engine.Line{Score: 0}, true},
		{engine.Line{Score: 4}, true},
		{engine.Line{Score: -4}, true},
		{engine.Line{Score: 5}, false},   // shows +0.1
		{engine.Line{Score: -30}, false}, // the bot is better
		{engine.Line{Score: 300}, false},
		{engine.Line{Score: 0, Mate: 5}, false},
	}
	for _, c := range cases {
		if got := AcceptsDraw(c.line); got != c.want {
			t.Errorf("score %d mate %d: got %v, want %v", c.line.Score, c.line.Mate, got, c.want)
		}
	}
}
