package chess

// Position is a complete chess position. It is a value type: MakeMove returns a
// new Position rather than mutating, which costs a ~120 byte copy but removes a
// whole class of undo bugs. Games are only ever replayed forwards here, so the
// copy never shows up in a profile.
type Position struct {
	byPiece  [6]bitboard
	byColor  [2]bitboard
	board    [64]uint8 // colour*6+piece, or empty
	stm      Color
	castling uint8
	ep       Square // only set when a pawn can actually capture there
	halfMove uint8
	fullMove uint16
	key      uint64
}

const empty uint8 = 12

func encode(c Color, p Piece) uint8 { return uint8(c)*6 + uint8(p) }

// castlingMask clears the rights that a move touching this square destroys.
var castlingMask [64]uint8

func init() {
	for i := range castlingMask {
		castlingMask[i] = 0xFF
	}
	castlingMask[SquareAt(4, 0)] &^= WhiteOO | WhiteOOO // e1
	castlingMask[SquareAt(7, 0)] &^= WhiteOO            // h1
	castlingMask[SquareAt(0, 0)] &^= WhiteOOO           // a1
	castlingMask[SquareAt(4, 7)] &^= BlackOO | BlackOOO // e8
	castlingMask[SquareAt(7, 7)] &^= BlackOO            // h8
	castlingMask[SquareAt(0, 7)] &^= BlackOOO           // a8
}

// Accessors

func (p *Position) SideToMove() Color   { return p.stm }
func (p *Position) Castling() uint8     { return p.castling }
func (p *Position) EnPassant() Square   { return p.ep }
func (p *Position) HalfMoveClock() int  { return int(p.halfMove) }
func (p *Position) FullMoveNumber() int { return int(p.fullMove) }

// Key is the Zobrist hash of the position: pieces, side to move, castling
// rights, and en passant only when it is actually available.
func (p *Position) Key() uint64 { return p.key }

func (p *Position) Occupied() bitboard        { return p.byColor[White] | p.byColor[Black] }
func (p *Position) ColorBB(c Color) bitboard  { return p.byColor[c] }
func (p *Position) PieceBB(pc Piece) bitboard { return p.byPiece[pc] }
func (p *Position) Pieces(c Color, pc Piece) bitboard {
	return p.byPiece[pc] & p.byColor[c]
}

// PieceAt reports the piece standing on s, if any.
func (p *Position) PieceAt(s Square) (Piece, Color, bool) {
	e := p.board[s]
	if e == empty {
		return NoPiece, White, false
	}
	return Piece(e % 6), Color(e / 6), true
}

// KingSquare returns where colour c's king stands.
func (p *Position) KingSquare(c Color) Square {
	return lsb(p.byPiece[King] & p.byColor[c])
}

// board mutation helpers; each keeps the Zobrist key in step.

func (p *Position) put(c Color, pc Piece, s Square) {
	p.byPiece[pc] |= bb(s)
	p.byColor[c] |= bb(s)
	p.board[s] = encode(c, pc)
	p.key ^= zPiece[c][pc][s]
}

func (p *Position) remove(c Color, pc Piece, s Square) {
	p.byPiece[pc] &^= bb(s)
	p.byColor[c] &^= bb(s)
	p.board[s] = empty
	p.key ^= zPiece[c][pc][s]
}

func (p *Position) move(c Color, pc Piece, from, to Square) {
	p.remove(c, pc, from)
	p.put(c, pc, to)
}

// AttackersTo returns every piece of either colour that attacks square s,
// given an occupancy. Passing an occupancy explicitly lets callers ask "who
// still attacks this if that piece were gone".
func (p *Position) AttackersTo(s Square, occ bitboard) bitboard {
	return (pawnAttacks[White][s] & p.byPiece[Pawn] & p.byColor[Black]) |
		(pawnAttacks[Black][s] & p.byPiece[Pawn] & p.byColor[White]) |
		(knightAttacks[s] & p.byPiece[Knight]) |
		(kingAttacks[s] & p.byPiece[King]) |
		(BishopAttacks(s, occ) & (p.byPiece[Bishop] | p.byPiece[Queen])) |
		(RookAttacks(s, occ) & (p.byPiece[Rook] | p.byPiece[Queen]))
}

// IsAttacked reports whether colour by attacks square s.
func (p *Position) IsAttacked(s Square, by Color) bool {
	occ := p.Occupied()
	if pawnAttacks[by.Opposite()][s]&p.Pieces(by, Pawn) != 0 {
		return true
	}
	if knightAttacks[s]&p.Pieces(by, Knight) != 0 {
		return true
	}
	if kingAttacks[s]&p.Pieces(by, King) != 0 {
		return true
	}
	if BishopAttacks(s, occ)&(p.byPiece[Bishop]|p.byPiece[Queen])&p.byColor[by] != 0 {
		return true
	}
	if RookAttacks(s, occ)&(p.byPiece[Rook]|p.byPiece[Queen])&p.byColor[by] != 0 {
		return true
	}
	return false
}

// InCheck reports whether the side to move is in check.
func (p *Position) InCheck() bool {
	return p.IsAttacked(p.KingSquare(p.stm), p.stm.Opposite())
}

// GivesCheck reports whether the side that just moved has left the opponent in
// check. Call it on the position after the move.
func (p *Position) GivesCheck() bool { return p.InCheck() }

// setEnPassant records an en passant square only when an enemy pawn is actually
// positioned to capture on it and doing so would be legal. Storing it
// unconditionally would give two identical-looking positions different Zobrist
// keys and split their statistics in the book.
func (p *Position) setEnPassant(s Square) {
	capturers := pawnAttacks[p.stm.Opposite()][s] & p.Pieces(p.stm, Pawn)
	for capturers != 0 {
		from := popLSB(&capturers)
		if p.enPassantIsLegal(from, s) {
			p.ep = s
			p.key ^= zEnPassa[s.File()]
			return
		}
	}
	p.ep = NoSquare
}

// enPassantIsLegal plays the capture on a scratch board to rule out the rare
// case where both pawns leave the same rank and expose the king to a rook.
func (p *Position) enPassantIsLegal(from, to Square) bool {
	captured := SquareAt(to.File(), from.Rank())
	occ := p.Occupied()&^bb(from)&^bb(captured) | bb(to)
	king := p.KingSquare(p.stm)
	them := p.stm.Opposite()
	if BishopAttacks(king, occ)&(p.byPiece[Bishop]|p.byPiece[Queen])&p.byColor[them]&^bb(captured) != 0 {
		return false
	}
	if RookAttacks(king, occ)&(p.byPiece[Rook]|p.byPiece[Queen])&p.byColor[them]&^bb(captured) != 0 {
		return false
	}
	return true
}

// MakeMove applies m and returns the resulting position. The move must be
// legal; generate moves with LegalMoves or validate with IsLegal first.
func (p *Position) MakeMove(m Move) Position {
	next := *p
	us, them := p.stm, p.stm.Opposite()
	from, to := m.From(), m.To()
	moving := Piece(p.board[from] % 6)

	// Clear the old en passant square from the key before anything else.
	if next.ep != NoSquare {
		next.key ^= zEnPassa[next.ep.File()]
		next.ep = NoSquare
	}

	captured, _, isCapture := p.PieceAt(to)
	next.halfMove++
	if moving == Pawn || isCapture || m.IsEnPassant() {
		next.halfMove = 0
	}

	switch m.kind() {
	case moveCastle:
		next.move(us, King, from, to)
		// Rook hops to the far side of the king.
		rookFrom, rookTo := castleRookSquares(to)
		next.move(us, Rook, rookFrom, rookTo)

	case moveEnPassant:
		next.move(us, Pawn, from, to)
		next.remove(them, Pawn, SquareAt(to.File(), from.Rank()))

	case movePromotion:
		if isCapture {
			next.remove(them, captured, to)
		}
		next.remove(us, Pawn, from)
		next.put(us, m.Promotion(), to)

	default:
		if isCapture {
			next.remove(them, captured, to)
		}
		next.move(us, moving, from, to)
	}

	// Castling rights die when a king or rook moves, or when a rook is taken.
	next.key ^= zCastling[next.castling]
	next.castling &= castlingMask[from] & castlingMask[to]
	next.key ^= zCastling[next.castling]

	next.stm = them
	next.key ^= zSideMove
	if us == Black {
		next.fullMove++
	}

	// A double pawn push may expose an en passant capture for the new mover.
	if moving == Pawn && abs(to.Rank()-from.Rank()) == 2 {
		next.setEnPassant(SquareAt(from.File(), (from.Rank()+to.Rank())/2))
	}
	return next
}

// castleRookSquares maps the king's destination to the rook's hop.
func castleRookSquares(kingTo Square) (from, to Square) {
	rank := kingTo.Rank()
	if kingTo.File() == 6 { // king side
		return SquareAt(7, rank), SquareAt(5, rank)
	}
	return SquareAt(0, rank), SquareAt(3, rank)
}

// MakeNullMove passes the turn. Used only for analysis helpers, never in a game.
func (p *Position) MakeNullMove() Position {
	next := *p
	if next.ep != NoSquare {
		next.key ^= zEnPassa[next.ep.File()]
		next.ep = NoSquare
	}
	next.stm = next.stm.Opposite()
	next.key ^= zSideMove
	next.halfMove++
	return next
}
