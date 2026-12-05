// Package chess implements a bitboard chess engine: legal move generation,
// FEN/SAN parsing, and Zobrist hashing. It has no external dependencies and is
// built to replay tens of millions of games from the Lichess dumps.
package chess

import "math/bits"

// Color is the side to move. White is 0 so it can index arrays directly.
type Color uint8

const (
	White Color = 0
	Black Color = 1
)

func (c Color) Opposite() Color { return c ^ 1 }

// Piece is a piece type without colour.
type Piece uint8

const (
	Pawn Piece = iota
	Knight
	Bishop
	Rook
	Queen
	King
	NoPiece
)

// Square is a board square, a1=0 through h8=63.
type Square uint8

const NoSquare Square = 64

func (s Square) File() int { return int(s) & 7 }
func (s Square) Rank() int { return int(s) >> 3 }

// SquareAt builds a square from a 0-based file and rank.
func SquareAt(file, rank int) Square { return Square(rank*8 + file) }

func (s Square) String() string {
	if s >= 64 {
		return "-"
	}
	return string([]byte{byte('a' + s.File()), byte('1' + s.Rank())})
}

// ParseSquare reads algebraic coordinates such as "e4".
func ParseSquare(s string) (Square, bool) {
	if len(s) != 2 || s[0] < 'a' || s[0] > 'h' || s[1] < '1' || s[1] > '8' {
		return NoSquare, false
	}
	return SquareAt(int(s[0]-'a'), int(s[1]-'1')), true
}

// Castling rights, one bit each.
const (
	WhiteOO uint8 = 1 << iota
	WhiteOOO
	BlackOO
	BlackOOO
)

// Move packs from/to/promotion/kind into 16 bits.
//
//	bits 0-5   from square
//	bits 6-11  to square
//	bits 12-13 promotion piece (0=knight 1=bishop 2=rook 3=queen)
//	bits 14-15 kind (see below)
type Move uint16

// Move kinds, stored in the top two bits.
const (
	moveNormal uint16 = iota
	movePromotion
	moveEnPassant
	moveCastle
)

const NoMove Move = 0

func NewMove(from, to Square) Move {
	return Move(uint16(from) | uint16(to)<<6)
}

func NewPromotion(from, to Square, promo Piece) Move {
	return Move(uint16(from) | uint16(to)<<6 | uint16(promo-Knight)<<12 | movePromotion<<14)
}

func NewEnPassant(from, to Square) Move {
	return Move(uint16(from) | uint16(to)<<6 | moveEnPassant<<14)
}

// NewCastle encodes castling as a king move to its destination square.
func NewCastle(from, to Square) Move {
	return Move(uint16(from) | uint16(to)<<6 | moveCastle<<14)
}

func (m Move) From() Square { return Square(m & 63) }
func (m Move) To() Square   { return Square((m >> 6) & 63) }

// Promotion returns the piece a pawn becomes, or NoPiece for other moves.
func (m Move) Promotion() Piece {
	if m.kind() != movePromotion {
		return NoPiece
	}
	return Knight + Piece((m>>12)&3)
}

func (m Move) kind() uint16      { return uint16(m) >> 14 }
func (m Move) IsPromotion() bool { return m.kind() == movePromotion }
func (m Move) IsEnPassant() bool { return m.kind() == moveEnPassant }
func (m Move) IsCastle() bool    { return m.kind() == moveCastle }

// String renders the move in UCI long algebraic notation ("e2e4", "e7e8q").
// Castling is emitted as king-to-destination, matching UCI's non-960 form.
func (m Move) String() string {
	if m == NoMove {
		return "0000"
	}
	s := m.From().String() + m.To().String()
	if p := m.Promotion(); p != NoPiece {
		s += string(pieceLetters[p])
	}
	return s
}

var pieceLetters = [7]byte{'p', 'n', 'b', 'r', 'q', 'k', '-'}
var pieceUpper = [7]byte{'P', 'N', 'B', 'R', 'Q', 'K', '-'}

// bitboard helpers

type bitboard = uint64

func bb(s Square) bitboard { return 1 << uint(s) }

// lsb returns the least significant set square. The board must be non-empty.
func lsb(b bitboard) Square { return Square(bits.TrailingZeros64(b)) }

// popLSB clears and returns the least significant set square.
func popLSB(b *bitboard) Square {
	s := lsb(*b)
	*b &= *b - 1
	return s
}

func popcount(b bitboard) int { return bits.OnesCount64(b) }

// File and rank masks.
const (
	fileA bitboard = 0x0101010101010101
	fileH bitboard = 0x8080808080808080
	rank1 bitboard = 0x00000000000000FF
	rank8 bitboard = 0xFF00000000000000
)

func fileMask(f int) bitboard { return fileA << uint(f) }
func rankMask(r int) bitboard { return rank1 << uint(8*r) }
