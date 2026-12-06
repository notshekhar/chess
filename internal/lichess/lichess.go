// Package lichess reads games from Lichess's public API: one game from its
// link (finished or still being played, broadcast games included) and a
// player's recent games. No login is needed.
package lichess

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"github.com/notshekhar/chess/internal/online"
)

// DefaultBase is Lichess's site, which also serves its API.
const DefaultBase = "https://lichess.org"

// userAgent identifies us, as Lichess asks of API clients.
const userAgent = "chess/0.1 (local chess analysis app)"

// PageSize is how many games one page of a player's list holds.
const PageSize = 25

// maxPages bounds paging: each page re-reads the ones before it (the API
// pages by time, not by number), so older games come from a link instead.
const maxPages = 8

var (
	// ErrNotAGameLink means the text isn't a Lichess game, broadcast or study link.
	ErrNotAGameLink = errors.New("that isn't a Lichess game link")
	// ErrNoPlayer means Lichess has no such username.
	ErrNoPlayer = errors.New("Lichess has no player with that username")
)

// Client talks to Lichess; Base is swappable so tests can use a fake server.
type Client struct {
	HTTP *http.Client
	Base string
}

// New returns a client for the real site.
func New() *Client {
	return &Client{HTTP: &http.Client{Timeout: 20 * time.Second}, Base: DefaultBase}
}

var (
	// lichess.org/broadcast/<tour>/<round>/<roundId>/<gameId> and lichess.org/study/<studyId>/<chapterId>
	chapterLink = regexp.MustCompile(`lichess\.org/(?:broadcast/[^/\s]+/[^/\s]+|study)/([a-zA-Z0-9]{8})/([a-zA-Z0-9]{8})`)
	// lichess.org/<gameId>, with or without the 4-letter player suffix or /black
	gameLink = regexp.MustCompile(`lichess\.org/(?:embed/game/)?([a-zA-Z0-9]{8})(?:[a-zA-Z0-9]{4})?(?:[/?#]|$)`)
	// Site pages whose names happen to be eight letters long.
	notGames = map[string]bool{"analysis": true, "training": true, "practice": true, "streamer": true, "tutorial": true, "features": true}
)

// IsLink reports whether text is a Lichess game, broadcast or study link.
func IsLink(text string) bool { return exportPath(text) != "" }

// exportPath is where the API serves the linked game's PGN, or "" if it isn't one.
func exportPath(link string) string {
	link = strings.TrimSpace(link)
	if m := chapterLink.FindStringSubmatch(link); m != nil {
		return "/api/study/" + m[1] + "/" + m[2] + ".pgn?clocks=true&comments=false&variations=false"
	}
	if m := gameLink.FindStringSubmatch(link); m != nil && !notGames[strings.ToLower(m[1])] {
		return "/game/export/" + m[1] + "?clocks=true&evals=false&literate=false"
	}
	return ""
}

// GameByLink reads the linked game as it stands; a game still being played
// (Result "*") comes back Live so the app can keep following it, with when
// its last move was played when Lichess says (for the running clock).
func (c *Client) GameByLink(ctx context.Context, link string) (*online.Fetched, error) {
	path := exportPath(link)
	if path == "" {
		return nil, ErrNotAGameLink
	}
	if m := chapterLink.FindStringSubmatch(link); m != nil {
		return c.chapter(ctx, path, link, m[1], m[2])
	}
	return c.game(ctx, path)
}

// game reads a Lichess game as JSON, which carries lastMoveAt beside the PGN.
func (c *Client) game(ctx context.Context, path string) (*online.Fetched, error) {
	var got struct {
		PGN        string `json:"pgn"`
		LastMoveAt int64  `json:"lastMoveAt"` // ms
	}
	if err := c.getJSON(ctx, path+"&pgnInJson=true", &got); err != nil {
		return nil, err
	}
	return fetched(got.PGN, got.LastMoveAt)
}

// chapter reads a study or broadcast chapter's PGN. A broadcast's round says
// how long the player to move has been thinking, which dates the last move.
func (c *Client) chapter(ctx context.Context, path, link, roundID, chapterID string) (*online.Fetched, error) {
	body, err := c.getText(ctx, path, "application/x-chess-pgn")
	if err != nil {
		return nil, err
	}
	var lastMoveAt int64
	if strings.Contains(link, "/broadcast/") {
		lastMoveAt = c.lastMoveInRound(ctx, roundID, chapterID)
	}
	return fetched(body, lastMoveAt)
}

// lastMoveInRound is when the chapter's last move was played, from the
// round's thinkTime (seconds); 0 if the round doesn't say.
func (c *Client) lastMoveInRound(ctx context.Context, roundID, chapterID string) int64 {
	var round struct {
		Games []struct {
			ID        string `json:"id"`
			ThinkTime *int64 `json:"thinkTime"`
		} `json:"games"`
	}
	if err := c.getJSON(ctx, "/api/broadcast/-/-/"+roundID, &round); err != nil {
		return 0
	}
	for _, g := range round.Games {
		if g.ID == chapterID && g.ThinkTime != nil {
			return time.Now().UnixMilli() - *g.ThinkTime*1000
		}
	}
	return 0
}

func fetched(pgn string, lastMoveAt int64) (*online.Fetched, error) {
	if strings.TrimSpace(pgn) == "" {
		return nil, errors.New("Lichess sent an empty game")
	}
	return &online.Fetched{PGN: pgn, Live: tagValue(pgn, "Result") == "*", White: tagValue(pgn, "White"), Black: tagValue(pgn, "Black"), LastMoveAt: lastMoveAt}, nil
}

func (c *Client) getText(ctx context.Context, path, accept string) (string, error) {
	res, err := c.get(ctx, path, accept)
	if err != nil {
		if errors.Is(err, ErrNoPlayer) {
			return "", errors.New("Lichess has no game at that link")
		}
		return "", err
	}
	defer res.Body.Close()
	body, err := io.ReadAll(res.Body)
	return string(body), err
}

func (c *Client) getJSON(ctx context.Context, path string, into any) error {
	body, err := c.getText(ctx, path, "application/json")
	if err != nil {
		return err
	}
	return json.Unmarshal([]byte(body), into)
}

// apiGame is one line of the player games stream.
type apiGame struct {
	ID         string `json:"id"`
	Variant    string `json:"variant"`
	Speed      string `json:"speed"`
	Status     string `json:"status"`
	Winner     string `json:"winner"`
	LastMoveAt int64  `json:"lastMoveAt"` // ms
	PGN        string `json:"pgn"`
	Players    struct {
		White apiPlayer `json:"white"`
		Black apiPlayer `json:"black"`
	} `json:"players"`
}

type apiPlayer struct {
	User    struct{ Name string } `json:"user"`
	Rating  int                   `json:"rating"`
	AILevel int                   `json:"aiLevel"`
}

// Recent returns the offset-th page of a player's finished standard games, newest first.
func (c *Client) Recent(ctx context.Context, username string, offset int) (*online.Month, error) {
	username = strings.TrimSpace(username)
	if username == "" {
		return nil, errors.New("enter a Lichess username")
	}
	offset = min(max(offset, 0), maxPages-1)
	want := (offset + 1) * PageSize
	path := fmt.Sprintf("/api/games/user/%s?max=%d&pgnInJson=true&clocks=true&ongoing=false", url.PathEscape(username), want)
	res, err := c.get(ctx, path, "application/x-ndjson")
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	var all []apiGame
	sc := bufio.NewScanner(res.Body)
	sc.Buffer(make([]byte, 0, 64<<10), 4<<20)
	for sc.Scan() {
		var g apiGame
		if json.Unmarshal(sc.Bytes(), &g) == nil {
			all = append(all, g)
		}
	}
	if err := sc.Err(); err != nil {
		return nil, err
	}
	page := &online.Month{Games: []online.Game{}, HasMore: len(all) == want && offset < maxPages-1}
	for _, g := range all[min(offset*PageSize, len(all)):] {
		if g.Variant == "standard" && g.PGN != "" {
			page.Games = append(page.Games, g.toGame(c.Base))
		}
	}
	return page, nil
}

// toGame puts a Lichess game in the shape chess.com's lists use.
func (g apiGame) toGame(base string) online.Game {
	return online.Game{
		URL: base + "/" + g.ID, PGN: g.PGN, TimeClass: timeClass(g.Speed), EndTime: g.LastMoveAt / 1000, Rules: "chess",
		White: g.player(g.Players.White, "white"), Black: g.player(g.Players.Black, "black"),
	}
}

func (g apiGame) player(p apiPlayer, side string) online.Player {
	name := p.User.Name
	switch {
	case p.AILevel > 0:
		name = fmt.Sprintf("Stockfish level %d", p.AILevel)
	case name == "":
		name = "Anonymous"
	}
	return online.Player{Username: name, Rating: p.Rating, Result: g.result(side)}
}

// result says how the game ended for one side, in chess.com's words.
func (g apiGame) result(side string) string {
	switch {
	case g.Winner == side:
		return "win"
	case g.Winner != "":
		switch g.Status {
		case "mate":
			return "checkmated"
		case "outoftime":
			return "timeout"
		case "timeout", "noStart":
			return "abandoned"
		default:
			return "resigned"
		}
	case g.Status == "stalemate":
		return "stalemate"
	default:
		return "agreed"
	}
}

func timeClass(speed string) string {
	switch speed {
	case "ultraBullet", "bullet":
		return "bullet"
	case "blitz":
		return "blitz"
	case "rapid", "classical":
		return "rapid"
	default:
		return "daily"
	}
}

func (c *Client) get(ctx context.Context, path, accept string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.Base+path, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", userAgent)
	req.Header.Set("Accept", accept)
	res, err := c.HTTP.Do(req)
	if err != nil {
		return nil, fmt.Errorf("couldn't reach Lichess: %w", err)
	}
	if res.StatusCode == http.StatusOK {
		return res, nil
	}
	res.Body.Close()
	switch res.StatusCode {
	case http.StatusNotFound:
		return nil, ErrNoPlayer
	case http.StatusTooManyRequests:
		return nil, errors.New("Lichess is rate-limiting us; try again in a minute")
	}
	return nil, fmt.Errorf("Lichess answered %s", res.Status)
}

var tagLine = regexp.MustCompile(`(?m)^\[(\w+) "((?:[^"\\]|\\.)*)"\]`)

// tagValue reads one PGN tag's value.
func tagValue(pgn, name string) string {
	for _, m := range tagLine.FindAllStringSubmatch(pgn, -1) {
		if m[1] == name {
			return m[2]
		}
	}
	return ""
}
