package chesscom

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"strings"
	"time"

	"github.com/notshekhar/chess/internal/online"
)

// eventLink matches a game in one of chess.com's broadcast events:
//
//	chess.com/events/2026-fide-chess-world-championship/09/Sindarov_Javokhir-Gukesh_D
var eventLink = regexp.MustCompile(`chess\.com/events/([^/?#\s]+)/([^/?#\s]+)/([^/?#\s]+)`)

// IsEventLink reports whether link points at a game in a chess.com event.
func IsEventLink(link string) bool { return eventLink.MatchString(link) }

// eventGame is the part of the events API's answer the app needs.
type eventGame struct {
	Game struct {
		Slug    string `json:"slug"`
		Result  string `json:"result"`
		StartAt string `json:"startAt"`
		// LastMoveAt is when the latest move was played: a live clock runs from it.
		LastMoveAt string                       `json:"lastMoveAt"`
		Site       string                       `json:"site"`
		WhiteElo   int                          `json:"whiteElo"`
		BlackElo   int                          `json:"blackElo"`
		White      struct{ Name, Title string } `json:"white"`
		Black      struct{ Name, Title string } `json:"black"`
	} `json:"game"`
	Room struct {
		Name        string `json:"name"`
		TimeControl string `json:"timeControl"`
	} `json:"room"`
	Moves []struct {
		Ply   int    `json:"ply"`
		CBN   string `json:"cbn"`   // "e2e4_e4": the move as UCI, then SAN
		Clock int64  `json:"clock"` // ms left after the move
	} `json:"moves"`
}

// EventGame reads one event game (finished or still being played) from the
// events API the event pages themselves use; the pages are closed to scripts.
func (c *Client) EventGame(ctx context.Context, link string) (*online.Fetched, error) {
	m := eventLink.FindStringSubmatch(link)
	if m == nil {
		return nil, ErrNotAGameLink
	}
	var g eventGame
	address := fmt.Sprintf("%s/events/v1/api/game/%s/%s/%s", c.Web, m[1], m[2], m[3])
	if err := c.do(ctx, http.MethodPost, address, &g); err != nil {
		if errors.Is(err, ErrNoPlayer) {
			return nil, errors.New("chess.com has no event game at that link")
		}
		return nil, err
	}
	if g.Game.Slug == "" {
		return nil, errors.New("couldn't read that event game on chess.com")
	}
	result := g.Game.Result
	live := result != "1-0" && result != "0-1" && result != "1/2-1/2"
	if live {
		result = "*"
	}
	return &online.Fetched{PGN: g.pgn(m[2], result), Live: live, White: g.Game.White.Name, Black: g.Game.Black.Name,
		LastMoveAt: unixMillis(g.Game.LastMoveAt)}, nil
}

// unixMillis reads an API time ("2026-12-06T16:03:57.406Z"); 0 if there's none.
func unixMillis(stamp string) int64 {
	t, err := time.Parse(time.RFC3339Nano, stamp)
	if err != nil {
		return 0
	}
	return t.UnixMilli()
}

// pgn writes the game out with its tags and each move's clock.
func (g eventGame) pgn(round, result string) string {
	var b strings.Builder
	tag := func(name, value string) {
		if value != "" && value != "0" {
			fmt.Fprintf(&b, "[%s %q]\n", name, value)
		}
	}
	date := ""
	if t, err := time.Parse(time.RFC3339, g.Game.StartAt); err == nil {
		date = t.Format("2006.01.02")
	}
	tag("Event", g.Room.Name)
	tag("Site", g.Game.Site)
	tag("Date", date)
	tag("Round", strings.TrimLeft(round, "0"))
	tag("White", g.Game.White.Name)
	tag("Black", g.Game.Black.Name)
	tag("WhiteTitle", g.Game.White.Title)
	tag("BlackTitle", g.Game.Black.Title)
	tag("WhiteElo", fmt.Sprint(g.Game.WhiteElo))
	tag("BlackElo", fmt.Sprint(g.Game.BlackElo))
	tag("TimeControl", g.Room.TimeControl)
	tag("Result", result)
	b.WriteString("\n")
	for i, mv := range g.Moves {
		_, san, ok := strings.Cut(mv.CBN, "_")
		if !ok {
			break
		}
		if i%2 == 0 {
			fmt.Fprintf(&b, "%d. ", i/2+1)
		}
		fmt.Fprintf(&b, "%s {[%%clk %s]} ", san, clock(mv.Clock))
	}
	b.WriteString(result + "\n")
	return b.String()
}

// clock formats milliseconds as the PGN clock comment wants, "1:59:57".
func clock(ms int64) string {
	s := max(ms, 0) / 1000
	return fmt.Sprintf("%d:%02d:%02d", s/3600, s/60%60, s%60)
}
