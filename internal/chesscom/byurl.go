package chesscom

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"time"
)

// ErrNotAGameLink means the text isn't a chess.com game link.
var ErrNotAGameLink = errors.New("that isn't a chess.com game link")

// gameLink matches chess.com's game page addresses:
//
//	chess.com/game/live/123, /game/daily/123, /game/123 (live),
//	/analysis/game/live/123, /live/game/123, /daily/game/123
var gameLink = regexp.MustCompile(`chess\.com/(?:analysis/)?(?:game/(?:(live|daily)/)?|(live|daily)/game/)(\d+)`)

// ParseGameLink reads a game link into its kind ("live" or "daily") and id.
func ParseGameLink(link string) (kind, id string, err error) {
	m := gameLink.FindStringSubmatch(strings.TrimSpace(link))
	if m == nil {
		return "", "", ErrNotAGameLink
	}
	kind = m[1] + m[2]
	if kind == "" {
		kind = "live"
	}
	return kind, m[3], nil
}

// GameByLink finds one game from its page link. The public API has no
// single-game lookup, so this asks the game page who played and when, then
// takes the game from that player's monthly archive.
func (c *Client) GameByLink(ctx context.Context, link string) (*Game, error) {
	kind, id, err := ParseGameLink(link)
	if err != nil {
		return nil, err
	}
	white, black, played, err := c.whoPlayed(ctx, kind, id)
	if err != nil {
		return nil, err
	}
	// A game can end in the month after it started; either player's archive has it.
	for _, player := range []string{white, black} {
		for _, month := range []time.Time{played, played.AddDate(0, 1, 0)} {
			games, err := c.month(ctx, fmt.Sprintf("%s/player/%s/games/%s", c.Base, url.PathEscape(strings.ToLower(player)), month.Format("2006/01")))
			if err != nil {
				continue
			}
			for _, g := range games {
				if strings.HasSuffix(g.URL, "/"+id) {
					return &g, nil
				}
			}
		}
	}
	return nil, errors.New("chess.com hasn't published that game yet (it can take a few minutes after it ends)")
}

// whoPlayed reads a game page's data for the players and the start date.
func (c *Client) whoPlayed(ctx context.Context, kind, id string) (white, black string, played time.Time, err error) {
	var page struct {
		Game struct {
			PgnHeaders struct {
				White string `json:"White"`
				Black string `json:"Black"`
				Date  string `json:"Date"`
			} `json:"pgnHeaders"`
		} `json:"game"`
	}
	if err := c.get(ctx, fmt.Sprintf("%s/callback/%s/game/%s", c.Web, kind, id), &page); err != nil {
		if errors.Is(err, ErrNoPlayer) {
			return "", "", time.Time{}, errors.New("chess.com has no game at that link")
		}
		return "", "", time.Time{}, err
	}
	h := page.Game.PgnHeaders
	played, err = time.Parse("2006.01.02", h.Date)
	if err != nil || h.White == "" {
		return "", "", time.Time{}, errors.New("couldn't read that game's page on chess.com")
	}
	return h.White, h.Black, played, nil
}
