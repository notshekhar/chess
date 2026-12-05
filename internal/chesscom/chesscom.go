// Package chesscom lists a player's games from chess.com's public API
// (https://www.chess.com/news/view/published-data-api). No login is needed:
// a player's games are published month by month, each with its full PGN.
package chesscom

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"sort"
	"strings"
	"time"

	"github.com/notshekhar/chess/internal/online"
)

// DefaultBase is the public API's root.
const DefaultBase = "https://api.chess.com/pub"

// userAgent identifies us, as chess.com asks of API clients.
const userAgent = "chess/0.1 (local chess analysis app)"

// ErrNoPlayer means chess.com has no such username.
var ErrNoPlayer = errors.New("chess.com has no player with that username")

// DefaultWeb is chess.com's site, whose game pages say who played a game.
const DefaultWeb = "https://www.chess.com"

// Client talks to the API; Base and Web are swappable so tests can use a fake server.
type Client struct {
	HTTP *http.Client
	Base string
	Web  string
}

// New returns a client for the real API.
func New() *Client {
	return &Client{HTTP: &http.Client{Timeout: 20 * time.Second}, Base: DefaultBase, Web: DefaultWeb}
}

// The shapes are shared with the other sites; these names keep callers stable.
type (
	Player = online.Player
	Game   = online.Game
	Month  = online.Month
)

// Recent returns the games of the offset-th newest month that has any
// (0 = the latest), skipping variants such as Chess960.
func (c *Client) Recent(ctx context.Context, username string, offset int) (*Month, error) {
	username = strings.ToLower(strings.TrimSpace(username))
	if username == "" {
		return nil, errors.New("enter a chess.com username")
	}
	archives, err := c.archives(ctx, username)
	if err != nil {
		return nil, err
	}
	index := len(archives) - 1 - offset
	if index < 0 {
		return &Month{Games: []Game{}}, nil
	}
	games, err := c.month(ctx, archives[index])
	if err != nil {
		return nil, err
	}
	return &Month{Label: monthLabel(archives[index]), Games: games, HasMore: index > 0}, nil
}

func (c *Client) archives(ctx context.Context, username string) ([]string, error) {
	var body struct {
		Archives []string `json:"archives"`
	}
	if err := c.get(ctx, c.Base+"/player/"+url.PathEscape(username)+"/games/archives", &body); err != nil {
		return nil, err
	}
	return body.Archives, nil
}

func (c *Client) month(ctx context.Context, archiveURL string) ([]Game, error) {
	var body struct {
		Games []Game `json:"games"`
	}
	if err := c.get(ctx, c.rebase(archiveURL), &body); err != nil {
		return nil, err
	}
	games := make([]Game, 0, len(body.Games))
	for _, g := range body.Games {
		if g.Rules == "chess" && g.PGN != "" {
			games = append(games, g)
		}
	}
	sort.Slice(games, func(i, j int) bool { return games[i].EndTime > games[j].EndTime })
	return games, nil
}

// rebase points an archive URL from the API at c.Base, so a test server
// receives the follow-up request too.
func (c *Client) rebase(archiveURL string) string {
	if rest, ok := strings.CutPrefix(archiveURL, DefaultBase); ok {
		return c.Base + rest
	}
	return archiveURL
}

func (c *Client) get(ctx context.Context, address string, into any) error {
	return c.do(ctx, http.MethodGet, address, into)
}

// do sends one request and decodes its JSON answer; a 404 is ErrNoPlayer.
func (c *Client) do(ctx context.Context, method, address string, into any) error {
	req, err := http.NewRequestWithContext(ctx, method, address, nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", userAgent)
	res, err := c.HTTP.Do(req)
	if err != nil {
		return fmt.Errorf("couldn't reach chess.com: %w", err)
	}
	defer res.Body.Close()
	switch {
	case res.StatusCode == http.StatusNotFound:
		return ErrNoPlayer
	case res.StatusCode == http.StatusTooManyRequests:
		return errors.New("chess.com is rate-limiting us; try again in a minute")
	case res.StatusCode != http.StatusOK:
		return fmt.Errorf("chess.com answered %s", res.Status)
	}
	return json.NewDecoder(res.Body).Decode(into)
}

func monthLabel(archiveURL string) string {
	parts := strings.Split(strings.TrimRight(archiveURL, "/"), "/")
	if len(parts) < 2 {
		return ""
	}
	return parts[len(parts)-2] + "/" + parts[len(parts)-1]
}
