package game

import (
	"strconv"
	"strings"
)

// Draws that depend on more than the board: the same position a third
// time, or fifty moves each without a capture or a pawn move.
const (
	Repetition Status = "repetition"
	FiftyMoves Status = "fifty"
)

// fiftyMovePlies is the halfmove clock at which the fifty-move rule ends
// the game: fifty moves by each side.
const fiftyMovePlies = 100

// repeatsToDraw is how many times one position must occur to draw.
const repeatsToDraw = 3

// InspectGame is Inspect for a position reached in a game. history, the
// FENs of the game's earlier positions, adds threefold repetition; the
// fifty-move rule reads the FEN's own halfmove clock.
func InspectGame(fen, before string, history []string) (*Position, error) {
	p, err := Inspect(fen, before)
	if err != nil || p.Status != Ongoing {
		return p, err
	}
	switch {
	case halfmoveClock(fen) >= fiftyMovePlies:
		p.Status = FiftyMoves
	case occurrences(fen, history)+1 >= repeatsToDraw:
		p.Status = Repetition
	}
	return p, nil
}

// halfmoveClock is the FEN's fifth field, 0 when it has none.
func halfmoveClock(fen string) int {
	fields := strings.Fields(fen)
	if len(fields) < 5 {
		return 0
	}
	n, _ := strconv.Atoi(fields[4])
	return n
}

// occurrences counts the earlier positions that are the same position as
// fen: the same pieces, side to move, castling rights and en-passant square.
func occurrences(fen string, history []string) int {
	key := positionKey(fen)
	n := 0
	for _, h := range history {
		if positionKey(h) == key {
			n++
		}
	}
	return n
}

func positionKey(fen string) string {
	fields := strings.Fields(fen)
	if len(fields) > 4 {
		fields = fields[:4]
	}
	return strings.Join(fields, " ")
}
