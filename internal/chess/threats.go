package chess

// threatValue is the pawn-unit worth used to judge whether a capture wins
// material; the king can't be won, only mated.
var threatValue = [7]int{1, 3, 3, 5, 9, 0, 0}

// Winnable reports whether `by` can take the piece on sq at a profit: it is
// undefended, or its cheapest attacker is worth less than it. It returns that
// cheapest attacker's square.
func (p *Position) Winnable(sq Square, by Color) (Square, bool) {
	target, color, ok := p.PieceAt(sq)
	if !ok || color == by || target == King {
		return NoSquare, false
	}
	occ := p.Occupied()
	attackers := p.AttackersTo(sq, occ) & p.byColor[by]
	if attackers == 0 {
		return NoSquare, false
	}
	var from Square
	cheapest := Piece(NoPiece)
	for pc := Pawn; pc <= King; pc++ {
		if bb := attackers & p.byPiece[pc]; bb != 0 {
			from, cheapest = lsb(bb), pc
			break
		}
	}
	defended := p.AttackersTo(sq, occ)&p.byColor[color]&^bb(sq) != 0
	if !defended || threatValue[cheapest] < threatValue[target] {
		return from, true
	}
	return NoSquare, false
}

// Threat is something the side that just moved can win next: the piece on
// To, taken by the one on From.
type Threat struct {
	From Square
	To   Square
}

// NewThreat finds the most valuable piece the side that just moved could now
// win, if that wasn't already on in `before` (the position before the move).
// A side in check has a bigger problem than a threat, so there is none then.
func (p *Position) NewThreat(before *Position) (Threat, bool) {
	if p.InCheck() {
		return Threat{}, false
	}
	mover := p.stm.Opposite()
	best, found, worth := Threat{}, false, 0
	for sq := Square(0); sq < 64; sq++ {
		from, ok := p.Winnable(sq, mover)
		if !ok {
			continue
		}
		target, _, _ := p.PieceAt(sq)
		if before != nil && wasWinnable(before, sq, target, mover) {
			continue
		}
		if v := threatValue[target]; v > worth {
			best, found, worth = Threat{From: from, To: sq}, true, v
		}
	}
	return best, found
}

func wasWinnable(before *Position, sq Square, target Piece, by Color) bool {
	piece, _, ok := before.PieceAt(sq)
	if !ok || piece != target {
		return false
	}
	_, winnable := before.Winnable(sq, by)
	return winnable
}
