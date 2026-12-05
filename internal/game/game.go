// Package game turns pasted text into a playable game and answers the board's
// questions about a position: which moves are legal and what a move does.
// It is the app's only source of chess rules.
package game

import (
	"fmt"
	"strings"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/pgn"
)

// Ply is one move as the board shows it.
type Ply struct {
	SAN   string `json:"san"`
	UCI   string `json:"uci"`
	FEN   string `json:"fen"` // the position after the move
	Check bool   `json:"check"`
	Mate  bool   `json:"mate"`
	Clock int    `json:"clock"` // seconds left after the move, -1 when unknown
}

// Game is a loaded game: where it starts and its mainline.
type Game struct {
	Tags     map[string]string `json:"tags"`
	StartFEN string            `json:"startFen"`
	Plies    []Ply             `json:"plies"`
	Result   string            `json:"result"`
}

// Status says how a position ends, if it does.
type Status string

const (
	Ongoing      Status = ""
	Checkmate    Status = "checkmate"
	Stalemate    Status = "stalemate"
	Insufficient Status = "insufficient"
)

// Position is what the board needs to accept moves in a position.
type Position struct {
	FEN    string   `json:"fen"`
	Turn   string   `json:"turn"` // "w" or "b"
	Legal  []string `json:"legal"`
	Check  bool     `json:"check"`
	Status Status   `json:"status"`
	Threat *Threat  `json:"threat,omitempty"`
}

// Threat is the idea of the move just played, as the board draws it: what
// the side that moved now attacks and could win (squares like "d7").
type Threat struct {
	From string `json:"from"`
	To   string `json:"to"`
}

// Load reads a FEN or a PGN. A FEN gives an empty game from that position.
func Load(text string) (*Game, error) {
	text = strings.TrimSpace(text)
	if pos, err := chess.ParseFEN(text); err == nil {
		return &Game{Tags: map[string]string{}, StartFEN: pos.FEN(), Plies: []Ply{}, Result: "*"}, nil
	}
	parsed, err := pgn.Parse(text)
	if err != nil {
		return nil, err
	}
	return replay(parsed)
}

// replay plays the PGN's SAN moves from its start position.
func replay(g *pgn.Game) (*Game, error) {
	start := chess.Start()
	if fen, ok := g.Tags["FEN"]; ok {
		pos, err := chess.ParseFEN(fen)
		if err != nil {
			return nil, fmt.Errorf("game: bad FEN tag: %w", err)
		}
		start = pos
	}
	out := &Game{Tags: g.Tags, StartFEN: start.FEN(), Plies: make([]Ply, 0, len(g.Moves)), Result: g.Result}
	pos := start
	for i, m := range g.Moves {
		move, err := pos.ParseSAN(m.SAN)
		if err != nil {
			return nil, fmt.Errorf("game: move %d (%s): %w", i/2+1, m.SAN, err)
		}
		ply, next := play(&pos, move)
		ply.Clock = m.Clock
		out.Plies = append(out.Plies, ply)
		pos = next
	}
	return out, nil
}

// Inspect describes a position for the board. before, the position the
// last move was played from (empty if unknown), lets it name the new threat.
func Inspect(fen, before string) (*Position, error) {
	pos, err := chess.ParseFEN(fen)
	if err != nil {
		return nil, err
	}
	moves := pos.LegalMoves()
	legal := make([]string, len(moves))
	for i, m := range moves {
		legal[i] = m.String()
	}
	turn := "w"
	if pos.SideToMove() == chess.Black {
		turn = "b"
	}
	out := &Position{FEN: pos.FEN(), Turn: turn, Legal: legal, Check: pos.InCheck(), Status: status(&pos, len(moves))}
	if prev, err := chess.ParseFEN(before); err == nil {
		if th, ok := pos.NewThreat(&prev); ok {
			out.Threat = &Threat{From: th.From.String(), To: th.To.String()}
		}
	}
	return out, nil
}

// Play applies one UCI move to a position.
func Play(fen, uci string) (*Ply, error) {
	pos, err := chess.ParseFEN(fen)
	if err != nil {
		return nil, err
	}
	move, err := pos.ParseUCI(uci)
	if err != nil {
		return nil, err
	}
	ply, _ := play(&pos, move)
	return &ply, nil
}

func play(pos *chess.Position, m chess.Move) (Ply, chess.Position) {
	san := pos.SAN(m)
	next := pos.MakeMove(m)
	return Ply{
		SAN:   san,
		UCI:   m.String(),
		FEN:   next.FEN(),
		Check: next.InCheck(),
		Mate:  next.IsCheckmate(),
		Clock: -1,
	}, next
}

func status(pos *chess.Position, legalCount int) Status {
	switch {
	case legalCount == 0 && pos.InCheck():
		return Checkmate
	case legalCount == 0:
		return Stalemate
	case pos.HasInsufficientMaterial():
		return Insufficient
	}
	return Ongoing
}

// SANLine converts a line of UCI moves from fen into SAN, stopping at the
// first move that is not legal (an engine line can outlive a stale position).
func SANLine(fen string, ucis []string) []string {
	pos, err := chess.ParseFEN(fen)
	if err != nil {
		return nil
	}
	out := make([]string, 0, len(ucis))
	for _, u := range ucis {
		m, err := pos.ParseUCI(u)
		if err != nil {
			break
		}
		out = append(out, pos.SAN(m))
		pos = pos.MakeMove(m)
	}
	return out
}
