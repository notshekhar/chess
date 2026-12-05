// Package pgn reads one pasted or opened PGN game: its tags, the mainline's
// SAN moves with any [%clk] times, and the result. Variations, NAGs and
// comments other than clocks are skipped; only the mainline is analysed.
package pgn

import (
	"errors"
	"strings"
)

// Game is the first game in a PGN text.
type Game struct {
	Tags   map[string]string
	Moves  []Move
	Result string // "1-0", "0-1", "1/2-1/2" or "*"
}

// Move is one mainline half-move.
type Move struct {
	SAN   string
	Clock int // seconds left after the move, -1 when not recorded
}

// ErrNoMoves means the text had neither tags nor moves.
var ErrNoMoves = errors.New("pgn: no game found")

// Parse reads the first game in text.
func Parse(text string) (*Game, error) {
	g := &Game{Tags: map[string]string{}, Result: "*"}
	body := readTags(text, g)
	readMovetext(body, g)
	if len(g.Moves) == 0 && len(g.Tags) == 0 {
		return nil, ErrNoMoves
	}
	if r, ok := g.Tags["Result"]; ok && g.Result == "*" {
		g.Result = r
	}
	return g, nil
}

// readTags consumes the [Key "Value"] header lines and returns the movetext
// that follows them, stopping at a second game's header.
func readTags(text string, g *Game) string {
	lines := strings.Split(strings.ReplaceAll(text, "\r\n", "\n"), "\n")
	i := 0
	for ; i < len(lines); i++ {
		line := strings.TrimSpace(lines[i])
		if line == "" {
			continue
		}
		if !strings.HasPrefix(line, "[") {
			break
		}
		if key, value, ok := parseTag(line); ok {
			g.Tags[key] = value
		}
	}
	var body []string
	for ; i < len(lines); i++ {
		if strings.HasPrefix(strings.TrimSpace(lines[i]), "[") && len(body) > 0 {
			break
		}
		body = append(body, lines[i])
	}
	return strings.Join(body, "\n")
}

func parseTag(line string) (key, value string, ok bool) {
	inner := strings.TrimSuffix(strings.TrimPrefix(line, "["), "]")
	key, rest, found := strings.Cut(inner, " ")
	if !found {
		return "", "", false
	}
	rest = strings.TrimSpace(rest)
	if len(rest) < 2 || rest[0] != '"' || rest[len(rest)-1] != '"' {
		return "", "", false
	}
	value = strings.ReplaceAll(rest[1:len(rest)-1], `\"`, `"`)
	return key, value, true
}

// readMovetext walks the movetext token by token.
func readMovetext(s string, g *Game) {
	for i := 0; i < len(s); {
		c := s[i]
		switch {
		case c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '.':
			i++
		case c == '{':
			end := strings.IndexByte(s[i:], '}')
			if end < 0 {
				return
			}
			if n := len(g.Moves); n > 0 {
				if secs, ok := clockIn(s[i+1 : i+end]); ok {
					g.Moves[n-1].Clock = secs
				}
			}
			i += end + 1
		case c == ';':
			end := strings.IndexByte(s[i:], '\n')
			if end < 0 {
				return
			}
			i += end
		case c == '(':
			i = skipVariation(s, i)
		case c == '$':
			i = tokenEnd(s, i+1)
		default:
			end := tokenEnd(s, i)
			readToken(s[i:end], g)
			i = end
		}
	}
}

func readToken(tok string, g *Game) {
	switch {
	case isResult(tok):
		g.Result = tok
	case tok[0] >= '0' && tok[0] <= '9':
		// A move number such as "12" (the dots are skipped separately).
	default:
		san := strings.TrimRight(tok, "!?")
		if san != "" {
			g.Moves = append(g.Moves, Move{SAN: san, Clock: -1})
		}
	}
}

func tokenEnd(s string, i int) int {
	for i < len(s) && !strings.ContainsRune(" \t\n\r{}();", rune(s[i])) {
		if s[i] == '.' && i+1 < len(s) && s[i+1] != '.' && !isMoveChar(s[i+1]) {
			return i
		}
		i++
	}
	return i
}

// isMoveChar lets "12.e4" split at the dot while "1-0" and "1/2-1/2" stay whole.
func isMoveChar(c byte) bool { return c == '-' || c == '/' }

func skipVariation(s string, i int) int {
	depth := 0
	for ; i < len(s); i++ {
		switch s[i] {
		case '(':
			depth++
		case ')':
			depth--
			if depth == 0 {
				return i + 1
			}
		case '{':
			if end := strings.IndexByte(s[i:], '}'); end >= 0 {
				i += end
			}
		}
	}
	return i
}

func isResult(tok string) bool {
	switch tok {
	case "1-0", "0-1", "1/2-1/2", "*":
		return true
	}
	return false
}

// clockIn reads "[%clk 0:03:21.4]" out of a comment into whole seconds.
func clockIn(comment string) (int, bool) {
	_, rest, found := strings.Cut(comment, "[%clk ")
	if !found {
		return 0, false
	}
	value, _, found := strings.Cut(rest, "]")
	if !found {
		return 0, false
	}
	value, _, _ = strings.Cut(strings.TrimSpace(value), ".")
	total := 0
	for _, part := range strings.Split(value, ":") {
		n := 0
		if part == "" {
			return 0, false
		}
		for _, c := range part {
			if c < '0' || c > '9' {
				return 0, false
			}
			n = n*10 + int(c-'0')
		}
		total = total*60 + n
	}
	return total, true
}
