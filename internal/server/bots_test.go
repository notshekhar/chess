package server

import (
	"bytes"
	"encoding/json"
	"io"
	"slices"
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/bot"
	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/game"
)

// Every bot, weakest to strongest, answers with a legal move and a think time
// from real Stockfish, through the same request the app sends.
func TestEveryBotPlaysALegalMoveWithAThinkTime(t *testing.T) {
	path, err := engine.Find("")
	if err != nil {
		t.Skip("stockfish not installed:", err)
	}
	s := New(path, io.Discard)
	defer s.close()
	fen := "r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3"
	pos, _ := game.Inspect(fen, "")
	for _, level := range bot.Levels {
		params, _ := json.Marshal(botMoveParams{FEN: fen, Level: level.ID, BaseMS: 180_000, MoveNumber: 10})
		out, err := s.dispatch(request{Method: "botMove", Params: params})
		if err != nil {
			t.Fatalf("%s: %v", level.Name, err)
		}
		res := out.(botMoveResult)
		if !slices.Contains(pos.Legal, res.UCI) {
			t.Errorf("%s played %q, not a legal move", level.Name, res.UCI)
		}
		if res.ThinkMS <= 0 {
			t.Errorf("%s thinks for %d ms", level.Name, res.ThinkMS)
		}
	}
}

func TestBotsAreListedWithRatings(t *testing.T) {
	var buf bytes.Buffer
	s := New("", &buf)
	out, err := s.dispatch(request{Method: "bots"})
	if err != nil {
		t.Fatal(err)
	}
	raw, _ := json.Marshal(out)
	if !strings.Contains(string(raw), `"rating":250`) || !strings.Contains(string(raw), `"rating":3200`) {
		t.Errorf("bots = %s", raw)
	}
}
