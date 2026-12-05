package chesscom

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestParseGameLink(t *testing.T) {
	cases := map[string][2]string{
		"https://www.chess.com/game/live/188730765968":           {"live", "188730765968"},
		"https://www.chess.com/game/daily/123?move=4":            {"daily", "123"},
		"chess.com/game/555":                                     {"live", "555"},
		"https://www.chess.com/analysis/game/live/77?tab=review": {"live", "77"},
		"  https://www.chess.com/live/game/9  ":                  {"live", "9"},
		"https://www.chess.com/daily/game/42":                    {"daily", "42"},
	}
	for link, want := range cases {
		kind, id, err := ParseGameLink(link)
		if err != nil || kind != want[0] || id != want[1] {
			t.Errorf("%q → %q %q %v, want %v", link, kind, id, err, want)
		}
	}
	for _, bad := range []string{"hikaru", "https://lichess.org/abcd1234", "https://www.chess.com/member/hikaru"} {
		if _, _, err := ParseGameLink(bad); err != ErrNotAGameLink {
			t.Errorf("%q accepted", bad)
		}
	}
}

// The game started on 30 November and ended in December; it's in the
// winner's December archive, and only the black player's archive is served.
func TestGameByLinkFindsItInTheNextMonth(t *testing.T) {
	mux := http.NewServeMux()
	mux.HandleFunc("/callback/live/game/987", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`{"game":{"pgnHeaders":{"White":"Alice","Black":"Bob","Date":"2026.11.30"}}}`))
	})
	mux.HandleFunc("/player/bob/games/2026/11", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`{"games":[]}`))
	})
	mux.HandleFunc("/player/bob/games/2026/12", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`{"games":[
			{"url":"https://www.chess.com/game/live/1987","pgn":"1. d4 *","rules":"chess","end_time":2},
			{"url":"https://www.chess.com/game/live/987","pgn":"1. e4 e5 *","rules":"chess","end_time":1,"white":{"username":"Alice"},"black":{"username":"Bob"}}
		]}`))
	})
	srv := httptest.NewServer(mux)
	defer srv.Close()
	c := &Client{HTTP: srv.Client(), Base: srv.URL, Web: srv.URL}

	g, err := c.GameByLink(context.Background(), "https://www.chess.com/game/live/987")
	if err != nil {
		t.Fatal(err)
	}
	if g.PGN != "1. e4 e5 *" || g.White.Username != "Alice" {
		t.Errorf("game = %+v", g)
	}
	if _, err := c.GameByLink(context.Background(), "https://www.chess.com/game/live/404"); err == nil {
		t.Error("missing game found")
	}
}
