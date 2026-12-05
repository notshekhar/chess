package chesscom

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// fakeAPI serves two archive months for "magnus" and 404s anyone else,
// answering with the real API's absolute archive URLs.
func fakeAPI(t *testing.T) *Client {
	t.Helper()
	mux := http.NewServeMux()
	mux.HandleFunc("/player/magnus/games/archives", func(w http.ResponseWriter, r *http.Request) {
		if !strings.HasPrefix(r.Header.Get("User-Agent"), "chess/") {
			t.Errorf("user agent = %q", r.Header.Get("User-Agent"))
		}
		w.Write([]byte(`{"archives":["` + DefaultBase + `/player/magnus/games/2026/11","` + DefaultBase + `/player/magnus/games/2026/12"]}`))
	})
	mux.HandleFunc("/player/magnus/games/2026/12", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`{"games":[
			{"url":"u1","pgn":"1. e4 e5 *","time_class":"blitz","end_time":100,"rules":"chess","white":{"username":"Magnus","rating":3200,"result":"win"},"black":{"username":"X","rating":2900,"result":"resigned"}},
			{"url":"u2","pgn":"1. d4 *","time_class":"bullet","end_time":300,"rules":"chess","white":{"username":"Y"},"black":{"username":"Magnus"}},
			{"url":"u3","pgn":"1. g3 *","time_class":"blitz","end_time":200,"rules":"chess960","white":{"username":"Z"},"black":{"username":"Magnus"}}
		]}`))
	})
	mux.HandleFunc("/player/magnus/games/2026/11", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`{"games":[{"url":"old","pgn":"1. c4 *","end_time":1,"rules":"chess","white":{},"black":{}}]}`))
	})
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return &Client{HTTP: srv.Client(), Base: srv.URL}
}

func TestRecentNewestMonthFirstWithoutVariants(t *testing.T) {
	m, err := fakeAPI(t).Recent(context.Background(), " Magnus ", 0)
	if err != nil {
		t.Fatal(err)
	}
	if m.Label != "2026/12" || !m.HasMore || len(m.Games) != 2 {
		t.Fatalf("month = %+v", m)
	}
	if m.Games[0].URL != "u2" || m.Games[1].URL != "u1" {
		t.Errorf("order = %s, %s; want newest first", m.Games[0].URL, m.Games[1].URL)
	}
	if m.Games[1].White.Rating != 3200 || m.Games[1].Black.Result != "resigned" {
		t.Errorf("players = %+v", m.Games[1])
	}
}

func TestOlderMonthsAndTheEnd(t *testing.T) {
	c := fakeAPI(t)
	m, err := c.Recent(context.Background(), "magnus", 1)
	if err != nil || m.Label != "2026/11" || m.HasMore || len(m.Games) != 1 {
		t.Fatalf("offset 1 = %+v, %v", m, err)
	}
	m, err = c.Recent(context.Background(), "magnus", 2)
	if err != nil || len(m.Games) != 0 {
		t.Fatalf("past the end = %+v, %v", m, err)
	}
}

func TestUnknownPlayer(t *testing.T) {
	if _, err := fakeAPI(t).Recent(context.Background(), "nobody", 0); !errors.Is(err, ErrNoPlayer) {
		t.Errorf("err = %v, want ErrNoPlayer", err)
	}
	if _, err := fakeAPI(t).Recent(context.Background(), "  ", 0); err == nil {
		t.Error("empty username accepted")
	}
}
