package chess

import (
	"fmt"
	"strconv"
	"strings"
)

// StartFEN is the standard initial position.
const StartFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

// Start returns the initial position.
func Start() Position {
	p, err := ParseFEN(StartFEN)
	if err != nil {
		panic("chess: start position does not parse: " + err.Error())
	}
	return p
}

var fenPieces = map[byte]struct {
	c Color
	p Piece
}{
	'P': {White, Pawn}, 'N': {White, Knight}, 'B': {White, Bishop},
	'R': {White, Rook}, 'Q': {White, Queen}, 'K': {White, King},
	'p': {Black, Pawn}, 'n': {Black, Knight}, 'b': {Black, Bishop},
	'r': {Black, Rook}, 'q': {Black, Queen}, 'k': {Black, King},
}

// ParseFEN reads a FEN string. The halfmove and fullmove fields are optional.
//
// The en passant field is normalised: a square is only kept when a pawn can
// actually capture there. Lichess and most GUIs emit the square after any
// double push, which would otherwise give two identical positions different
// Zobrist keys and split their statistics in the book.
func ParseFEN(fen string) (Position, error) {
	fields := strings.Fields(fen)
	if len(fields) < 4 {
		return Position{}, fmt.Errorf("chess: FEN needs at least 4 fields, got %d", len(fields))
	}

	var p Position
	for i := range p.board {
		p.board[i] = empty
	}

	rank := 7
	file := 0
	for i := 0; i < len(fields[0]); i++ {
		ch := fields[0][i]
		switch {
		case ch == '/':
			if file != 8 {
				return Position{}, fmt.Errorf("chess: rank %d has %d files", 8-rank, file)
			}
			rank--
			file = 0
			if rank < 0 {
				return Position{}, fmt.Errorf("chess: too many ranks in FEN")
			}
		case ch >= '1' && ch <= '8':
			file += int(ch - '0')
		default:
			cp, ok := fenPieces[ch]
			if !ok {
				return Position{}, fmt.Errorf("chess: bad piece %q in FEN", ch)
			}
			if file > 7 || rank < 0 {
				return Position{}, fmt.Errorf("chess: piece outside the board in FEN")
			}
			p.put(cp.c, cp.p, SquareAt(file, rank))
			file++
		}
	}
	if rank != 0 || file != 8 {
		return Position{}, fmt.Errorf("chess: FEN board is not 8x8")
	}

	switch fields[1] {
	case "w":
		p.stm = White
	case "b":
		p.stm = Black
		p.key ^= zSideMove
	default:
		return Position{}, fmt.Errorf("chess: bad side to move %q", fields[1])
	}

	if fields[2] != "-" {
		for i := 0; i < len(fields[2]); i++ {
			switch fields[2][i] {
			case 'K':
				p.castling |= WhiteOO
			case 'Q':
				p.castling |= WhiteOOO
			case 'k':
				p.castling |= BlackOO
			case 'q':
				p.castling |= BlackOOO
			default:
				return Position{}, fmt.Errorf("chess: bad castling right %q", fields[2][i])
			}
		}
	}
	p.key ^= zCastling[p.castling]

	p.ep = NoSquare
	if fields[3] != "-" {
		s, ok := ParseSquare(fields[3])
		if !ok {
			return Position{}, fmt.Errorf("chess: bad en passant square %q", fields[3])
		}
		p.setEnPassant(s) // normalises and updates the key
	}

	p.fullMove = 1
	if len(fields) >= 5 {
		if n, err := strconv.Atoi(fields[4]); err == nil && n >= 0 && n < 256 {
			p.halfMove = uint8(n)
		}
	}
	if len(fields) >= 6 {
		if n, err := strconv.Atoi(fields[5]); err == nil && n > 0 {
			p.fullMove = uint16(n)
		}
	}

	if popcount(p.Pieces(White, King)) != 1 || popcount(p.Pieces(Black, King)) != 1 {
		return Position{}, fmt.Errorf("chess: each side needs exactly one king")
	}
	return p, nil
}

// FEN renders the position as a FEN string.
func (p *Position) FEN() string {
	var sb strings.Builder
	for rank := 7; rank >= 0; rank-- {
		run := 0
		for file := 0; file < 8; file++ {
			pc, c, ok := p.PieceAt(SquareAt(file, rank))
			if !ok {
				run++
				continue
			}
			if run > 0 {
				sb.WriteByte(byte('0' + run))
				run = 0
			}
			if c == White {
				sb.WriteByte(pieceUpper[pc])
			} else {
				sb.WriteByte(pieceLetters[pc])
			}
		}
		if run > 0 {
			sb.WriteByte(byte('0' + run))
		}
		if rank > 0 {
			sb.WriteByte('/')
		}
	}

	if p.stm == White {
		sb.WriteString(" w ")
	} else {
		sb.WriteString(" b ")
	}

	if p.castling == 0 {
		sb.WriteByte('-')
	} else {
		for i, ch := range []byte{'K', 'Q', 'k', 'q'} {
			if p.castling&(1<<uint(i)) != 0 {
				sb.WriteByte(ch)
			}
		}
	}

	sb.WriteByte(' ')
	sb.WriteString(p.ep.String())
	sb.WriteByte(' ')
	sb.WriteString(strconv.Itoa(int(p.halfMove)))
	sb.WriteByte(' ')
	sb.WriteString(strconv.Itoa(int(p.fullMove)))
	return sb.String()
}

func (p *Position) String() string { return p.FEN() }
