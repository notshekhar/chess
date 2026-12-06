package chesscom

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/game"
)

// fakeEvents answers the events API for one game, like chess.com: POST only.
func fakeEvents(t *testing.T, result string) *Client {
	t.Helper()
	mux := http.NewServeMux()
	mux.HandleFunc("/events/v1/api/game/wc-2026/09/Sindarov_Javokhir-Gukesh_D", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "Method Not Allowed", http.StatusMethodNotAllowed)
			return
		}
		w.Write([]byte(`{"game":{"slug":"Sindarov_Javokhir-Gukesh_D","result":"` + result + `","startAt":"2026-12-04T14:00:06.204Z","lastMoveAt":"2026-12-04T15:31:02.500Z",
			"site":"Geneva, CH","whiteElo":2782,"blackElo":2710,"white":{"name":"Sindarov, Javokhir","title":"GM"},"black":{"name":"Gukesh D","title":"GM"}},
			"room":{"name":"FIDE World Championship 2026","timeControl":"40/7200+0:1800+30"},
			"moves":[{"ply":0,"cbn":"e2e4_e4","clock":7197000},{"ply":1,"cbn":"e7e5_e5","clock":7180000},{"ply":2,"cbn":"g1f3_Nf3","clock":3725000}]}`))
	})
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return &Client{HTTP: srv.Client(), Web: srv.URL}
}

const worldChampionshipLink = "https://www.chess.com/events/wc-2026/09/Sindarov_Javokhir-Gukesh_D"

func TestEventGameBecomesAPGNTheBoardLoads(t *testing.T) {
	got, err := fakeEvents(t, "1/2-1/2").EventGame(context.Background(), worldChampionshipLink)
	if err != nil {
		t.Fatal(err)
	}
	if got.Live || got.White != "Sindarov, Javokhir" {
		t.Errorf("fetched = %+v", got)
	}
	for _, want := range []string{`[Event "FIDE World Championship 2026"]`, `[Round "9"]`, `[WhiteElo "2782"]`, "1. e4 {[%clk 1:59:57]} e5 {[%clk 1:59:40]} 2. Nf3 {[%clk 1:02:05]} 1/2-1/2"} {
		if !strings.Contains(got.PGN, want) {
			t.Errorf("PGN lacks %q:\n%s", want, got.PGN)
		}
	}
	loaded, err := game.Load(got.PGN)
	if err != nil || len(loaded.Plies) != 3 || loaded.Plies[2].Clock != 3725 {
		t.Fatalf("load = %+v, %v", loaded, err)
	}
}

func TestEventGameStillBeingPlayedIsLive(t *testing.T) {
	got, err := fakeEvents(t, "").EventGame(context.Background(), worldChampionshipLink)
	if err != nil || !got.Live || !strings.HasSuffix(strings.TrimSpace(got.PGN), "*") {
		t.Fatalf("fetched = %+v, %v", got, err)
	}
}

// A live clock runs from when the last move was really played: chess.com
// says so in lastMoveAt, and without it the clock would start from whenever
// the app opened the game (minutes or an hour off in a classical game).
func TestEventGameSaysWhenTheLastMoveWasPlayed(t *testing.T) {
	got, err := fakeEvents(t, "").EventGame(context.Background(), worldChampionshipLink)
	if err != nil {
		t.Fatal(err)
	}
	if want := int64(1796398262500); got.LastMoveAt != want {
		t.Errorf("LastMoveAt = %d, want %d (2026-12-04 15:31:02.5 UTC)", got.LastMoveAt, want)
	}
}

func TestEventLinks(t *testing.T) {
	if !IsEventLink(worldChampionshipLink) || IsEventLink("https://www.chess.com/game/live/123") {
		t.Error("event links misread")
	}
}
