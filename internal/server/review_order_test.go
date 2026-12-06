package server

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"testing"

	"github.com/notshekhar/chess/internal/engine"
)

// A review whose positions are all remembered finishes at once. Its id must
// still reach the app before any of its events, or the app (which only takes
// events for ids it knows) drops them all and waits on "Reviewing 100%"
// forever: what a live game ending in a draw (no new move) did.
func TestReviewIDArrivesBeforeItsEvents(t *testing.T) {
	path, err := engine.Find("")
	if err != nil {
		t.Skip("stockfish not installed:", err)
	}
	in, toServer := io.Pipe()
	fromServer, out := io.Pipe()
	s := New(path, out)
	go s.Serve(in)
	defer toServer.Close()
	lines := bufio.NewScanner(fromServer)

	moves := []string{"e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6"}
	// The first review fills the memo; every later one is answered from it.
	for id := 1; id <= 25; id++ {
		params, _ := json.Marshal(reviewParams{StartFEN: startFEN, Moves: moves, Depth: minReviewDepth})
		fmt.Fprintf(toServer, "{\"id\":%d,\"method\":\"review\",\"params\":%s}\n", id, params)
		if early := readReview(t, lines, id); early > 0 {
			t.Fatalf("review %d: %d events came before its id", id, early)
		}
	}
}

// readReview reads until the review asked for by request id is done, and
// returns how many of its events came before the reply naming it.
func readReview(t *testing.T, lines *bufio.Scanner, id int) (early int) {
	t.Helper()
	reviewID := 0
	waiting := map[int]int{} // events per review id, before its reply
	for lines.Scan() {
		var line struct {
			ID     int    `json:"id"`
			Event  string `json:"event"`
			Result struct {
				Review int `json:"review"`
			} `json:"result"`
			Data struct {
				Review int `json:"review"`
			} `json:"data"`
		}
		if err := json.Unmarshal(lines.Bytes(), &line); err != nil {
			t.Fatal(err)
		}
		switch {
		case line.Event == "" && line.ID == id:
			reviewID = line.Result.Review
			// Its done may already have gone by.
			if early = waiting[reviewID]; early > 0 {
				return early
			}
		case line.Event != "" && reviewID == 0:
			waiting[line.Data.Review]++
		case line.Event == "reviewDone" && line.Data.Review == reviewID:
			return early
		}
	}
	t.Fatal("output ended before the review was done")
	return 0
}

const startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
