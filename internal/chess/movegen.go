package chess

// MoveList is a fixed-capacity move buffer. 218 is the highest number of legal
// moves any reachable position is known to have; 256 leaves headroom and keeps
// generation allocation-free, which matters when replaying millions of games.
type MoveList struct {
	moves [256]Move
	n     int
}

func (l *MoveList) add(m Move)    { l.moves[l.n] = m; l.n++ }
func (l *MoveList) Len() int      { return l.n }
func (l *MoveList) At(i int) Move { return l.moves[i] }
func (l *MoveList) Moves() []Move { return l.moves[:l.n] }
func (l *MoveList) Reset()        { l.n = 0 }

// LegalMoves returns every legal move in the position.
func (p *Position) LegalMoves() []Move {
	var l MoveList
	p.GenerateLegal(&l)
	out := make([]Move, l.n)
	copy(out, l.Moves())
	return out
}

// GenerateLegal fills l with the legal moves. Moves are produced legal by
// construction: king destinations are tested against an occupancy with the king
// removed, pinned pieces are confined to their pin line, and when in check
// every other piece must land on the block-or-capture mask.
func (p *Position) GenerateLegal(l *MoveList) {
	l.Reset()
	us, them := p.stm, p.stm.Opposite()
	king := p.KingSquare(us)
	occ := p.Occupied()
	ourPieces := p.byColor[us]
	checkers := p.AttackersTo(king, occ) & p.byColor[them]

	// King moves. Remove the king from the occupancy so a sliding checker's
	// ray is seen to continue through the square it is currently standing on.
	occWithoutKing := occ &^ bb(king)
	for targets := kingAttacks[king] &^ ourPieces; targets != 0; {
		to := popLSB(&targets)
		if !p.isAttackedWith(to, them, occWithoutKing) {
			l.add(NewMove(king, to))
		}
	}

	// In double check only the king may move.
	if popcount(checkers) > 1 {
		return
	}

	// Everything else must resolve the check, if there is one.
	target := ^ourPieces
	if checkers != 0 {
		checker := lsb(checkers)
		target = betweenBB[king][checker] | checkers
	}

	pinned, pinLines := p.pinInfo(king, us)

	p.genPawns(l, target, pinned, pinLines, king)
	p.genPiece(l, Knight, target, pinned, pinLines)
	p.genPiece(l, Bishop, target, pinned, pinLines)
	p.genPiece(l, Rook, target, pinned, pinLines)
	p.genPiece(l, Queen, target, pinned, pinLines)

	if checkers == 0 {
		p.genCastles(l, occ, them)
	}
}

// isAttackedWith is IsAttacked against a caller-supplied occupancy.
func (p *Position) isAttackedWith(s Square, by Color, occ bitboard) bool {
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

// pinInfo finds our absolutely pinned pieces. For each, pinLines records the
// line through the king it is allowed to stay on. Sliders are looked at through
// our own pieces: exactly one of ours between king and slider means a pin.
func (p *Position) pinInfo(king Square, us Color) (bitboard, [64]bitboard) {
	var pinned bitboard
	var lines [64]bitboard
	them := us.Opposite()
	occ := p.Occupied()

	snipers := (RookAttacks(king, p.byColor[them]) & (p.byPiece[Rook] | p.byPiece[Queen])) |
		(BishopAttacks(king, p.byColor[them]) & (p.byPiece[Bishop] | p.byPiece[Queen]))
	snipers &= p.byColor[them]

	for snipers != 0 {
		sniper := popLSB(&snipers)
		between := betweenBB[king][sniper] & occ
		if between != 0 && popcount(between) == 1 && between&p.byColor[us] != 0 {
			s := lsb(between)
			pinned |= between
			lines[s] = lineBB[king][sniper]
		}
	}
	return pinned, lines
}

// allowed restricts a piece's destinations to its pin line, if it is pinned.
func allowed(from Square, pinned bitboard, lines [64]bitboard) bitboard {
	if pinned&bb(from) == 0 {
		return ^bitboard(0)
	}
	return lines[from]
}

func (p *Position) genPiece(l *MoveList, pc Piece, target, pinned bitboard, lines [64]bitboard) {
	occ := p.Occupied()
	for from := p.Pieces(p.stm, pc); from != 0; {
		s := popLSB(&from)
		var att bitboard
		switch pc {
		case Knight:
			att = knightAttacks[s]
		case Bishop:
			att = BishopAttacks(s, occ)
		case Rook:
			att = RookAttacks(s, occ)
		case Queen:
			att = QueenAttacks(s, occ)
		}
		for to := att & target & allowed(s, pinned, lines); to != 0; {
			l.add(NewMove(s, popLSB(&to)))
		}
	}
}

func (p *Position) genPawns(l *MoveList, target, pinned bitboard, lines [64]bitboard, king Square) {
	us := p.stm
	them := us.Opposite()
	occ := p.Occupied()
	pawns := p.Pieces(us, Pawn)

	dir := 1
	startRank, promoRank := 1, 7
	if us == Black {
		dir, startRank, promoRank = -1, 6, 0
	}

	for pawns != 0 {
		from := popLSB(&pawns)
		mask := allowed(from, pinned, lines)
		f, r := from.File(), from.Rank()

		// Pushes.
		one := SquareAt(f, r+dir)
		if occ&bb(one) == 0 {
			if bb(one)&target&mask != 0 {
				addPawnMove(l, from, one, promoRank)
			}
			if r == startRank {
				two := SquareAt(f, r+2*dir)
				if occ&bb(two) == 0 && bb(two)&target&mask != 0 {
					l.add(NewMove(from, two))
				}
			}
		}

		// Captures.
		for caps := pawnAttacks[us][from] & p.byColor[them] & target & mask; caps != 0; {
			addPawnMove(l, from, popLSB(&caps), promoRank)
		}

		// En passant. The captured pawn does not sit on the destination square,
		// so neither the pin mask nor the check target mask describes it
		// correctly; it gets its own board-level legality test.
		if p.ep != NoSquare && pawnAttacks[us][from]&bb(p.ep) != 0 {
			captured := SquareAt(p.ep.File(), from.Rank())
			// Legal if it resolves the check (by taking the checking pawn or
			// blocking) and does not expose the king along the vacated rank.
			if target&(bb(p.ep)|bb(captured)) != 0 && p.epLegalFrom(from, p.ep, king) {
				l.add(NewEnPassant(from, p.ep))
			}
		}
	}
}

// epLegalFrom re-tests an en passant capture on a scratch occupancy, covering
// both the pin on the capturing pawn and the two-pawns-leave-the-rank case.
func (p *Position) epLegalFrom(from, to, king Square) bool {
	us := p.stm
	them := us.Opposite()
	captured := SquareAt(to.File(), from.Rank())
	occ := (p.Occupied() &^ bb(from) &^ bb(captured)) | bb(to)
	enemy := p.byColor[them] &^ bb(captured)
	if BishopAttacks(king, occ)&(p.byPiece[Bishop]|p.byPiece[Queen])&enemy != 0 {
		return false
	}
	if RookAttacks(king, occ)&(p.byPiece[Rook]|p.byPiece[Queen])&enemy != 0 {
		return false
	}
	return true
}

func addPawnMove(l *MoveList, from, to Square, promoRank int) {
	if to.Rank() == promoRank {
		l.add(NewPromotion(from, to, Queen))
		l.add(NewPromotion(from, to, Rook))
		l.add(NewPromotion(from, to, Bishop))
		l.add(NewPromotion(from, to, Knight))
		return
	}
	l.add(NewMove(from, to))
}

func (p *Position) genCastles(l *MoveList, occ bitboard, them Color) {
	us := p.stm
	rank := 0
	kingSide, queenSide := WhiteOO, WhiteOOO
	if us == Black {
		rank, kingSide, queenSide = 7, BlackOO, BlackOOO
	}
	e := SquareAt(4, rank)

	if p.castling&kingSide != 0 {
		f, g := SquareAt(5, rank), SquareAt(6, rank)
		if occ&(bb(f)|bb(g)) == 0 && !p.IsAttacked(f, them) && !p.IsAttacked(g, them) {
			l.add(NewCastle(e, g))
		}
	}
	if p.castling&queenSide != 0 {
		b, c, d := SquareAt(1, rank), SquareAt(2, rank), SquareAt(3, rank)
		// b1/b8 must be empty but may be attacked: the king never crosses it.
		if occ&(bb(b)|bb(c)|bb(d)) == 0 && !p.IsAttacked(c, them) && !p.IsAttacked(d, them) {
			l.add(NewCastle(e, c))
		}
	}
}

// IsLegal reports whether m is a legal move in this position.
func (p *Position) IsLegal(m Move) bool {
	var l MoveList
	p.GenerateLegal(&l)
	for _, c := range l.Moves() {
		if c == m {
			return true
		}
	}
	return false
}

// IsCheckmate reports whether the side to move has been mated.
func (p *Position) IsCheckmate() bool {
	var l MoveList
	p.GenerateLegal(&l)
	return l.n == 0 && p.InCheck()
}

// IsStalemate reports whether the side to move has no legal move but is safe.
func (p *Position) IsStalemate() bool {
	var l MoveList
	p.GenerateLegal(&l)
	return l.n == 0 && !p.InCheck()
}

// HasInsufficientMaterial reports whether neither side can possibly mate.
func (p *Position) HasInsufficientMaterial() bool {
	if p.byPiece[Pawn]|p.byPiece[Rook]|p.byPiece[Queen] != 0 {
		return false
	}
	minors := popcount(p.byPiece[Knight] | p.byPiece[Bishop])
	if minors <= 1 {
		return true // K v K, K+minor v K
	}
	if minors == 2 && popcount(p.byPiece[Bishop]) == 2 {
		// Two bishops only draw outright when they share a square colour.
		const dark bitboard = 0xAA55AA55AA55AA55
		b := p.byPiece[Bishop]
		return popcount(b&dark) != 1
	}
	return false
}
