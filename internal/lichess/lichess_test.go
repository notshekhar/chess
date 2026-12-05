package lichess

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

const livePGN = "[Event \"Rated blitz game\"]\n[White \"alice\"]\n[Black \"bob\"]\n[Result \"*\"]\n\n1. e4 { [%clk 0:05:00] } e5 *\n"

// fakeLichess serves one live game, one broadcast chapter and alice's games.
func fakeLichess(t *testing.T) *Client {
	t.Helper()
	mux := http.NewServeMux()
	mux.HandleFunc("/game/export/AbCd1234", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Query().Get("clocks") != "true" || !strings.HasPrefix(r.Header.Get("User-Agent"), "chess/") {
			t.Errorf("export request = %s, UA %q", r.URL, r.Header.Get("User-Agent"))
		}
		w.Write([]byte(livePGN))
	})
	mux.HandleFunc("/api/study/Round123/Game4567.pgn", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(strings.ReplaceAll(livePGN, `"*"]`, `"1-0"]`)))
	})
	mux.HandleFunc("/api/games/user/alice", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Accept") != "application/x-ndjson" {
			t.Errorf("accept = %q", r.Header.Get("Accept"))
		}
		var max int
		fmt.Sscan(r.URL.Query().Get("max"), &max)
		for i := range max {
			variant := "standard"
			if i == 1 {
				variant = "chess960"
			}
			fmt.Fprintf(w, `{"id":"g%07d","variant":%q,"speed":"blitz","status":"mate","winner":"white","lastMoveAt":%d,"pgn":"1. e4 *",`+
				`"players":{"white":{"user":{"name":"alice"},"rating":1500},"black":{"aiLevel":3}}}`+"\n", i, variant, (1000-i)*1000)
		}
	})
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return &Client{HTTP: srv.Client(), Base: srv.URL}
}

func TestGameLinksReadEveryShape(t *testing.T) {
	c := fakeLichess(t)
	for _, link := range []string{"https://lichess.org/AbCd1234", "lichess.org/AbCd1234wxyz", "https://lichess.org/AbCd1234/black#12"} {
		got, err := c.GameByLink(context.Background(), link)
		if err != nil || !got.Live || got.White != "alice" || got.Black != "bob" {
			t.Errorf("%s: %+v, %v", link, got, err)
		}
	}
	got, err := c.GameByLink(context.Background(), "https://lichess.org/broadcast/wcc/round-9/Round123/Game4567")
	if err != nil || got.Live {
		t.Errorf("broadcast game: %+v, %v", got, err)
	}
}

func TestNotGameLinks(t *testing.T) {
	for _, text := range []string{"https://lichess.org/analysis", "https://lichess.org/@/alice", "chess.com/game/live/1", "e4 e5"} {
		if IsLink(text) {
			t.Errorf("%q read as a game link", text)
		}
	}
}

func TestRecentPagesInChessComsShape(t *testing.T) {
	c := fakeLichess(t)
	first, err := c.Recent(context.Background(), "alice", 0)
	if err != nil {
		t.Fatal(err)
	}
	if len(first.Games) != PageSize-1 || !first.HasMore {
		t.Fatalf("first page: %d games, more %v (chess960 skipped)", len(first.Games), first.HasMore)
	}
	g := first.Games[0]
	if g.White.Result != "win" || g.Black.Result != "checkmated" || g.Black.Username != "Stockfish level 3" || g.TimeClass != "blitz" || g.EndTime != 1000 {
		t.Errorf("game = %+v", g)
	}
	second, _ := c.Recent(context.Background(), "alice", 1)
	if len(second.Games) != PageSize || second.Games[0].URL == first.Games[0].URL {
		t.Errorf("second page didn't move on: %d games", len(second.Games))
	}
}

func TestUnknownPlayer(t *testing.T) {
	if _, err := fakeLichess(t).Recent(context.Background(), "nobody", 0); err != ErrNoPlayer {
		t.Errorf("err = %v", err)
	}
}
