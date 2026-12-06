package review

import (
	"math"
	"math/bits"

	"github.com/notshekhar/chess/internal/chess"
)

// pieceValue is the usual pawn-unit material count.
var pieceValue = [7]float64{1, 3, 3, 5, 9, 0, 0}

// offerFloor is how much (pawns) the opponent must win by taking a piece for
// it to be a real offer: Chess.com's brilliants almost all hand over two
// points or more on the square, so a pawn or an even trade never counts.
const offerFloor = 2

// offersMaterial reports a real sacrifice: after the move, one of the mover's
// knights, bishops, rooks or queens can be taken for a clear gain, and that
// offer is new, made by this move (moving a piece into danger, or uncovering
// another). A piece already hanging and simply left there doesn't count, nor
// does a move whose point is to take a hanging piece out of danger.
func offersMaterial(before, after *chess.Position, played chess.Move) bool {
	_, ok := offered(before, after, played)
	return ok
}

// offered is the most valuable piece the move newly offers, for saying
// which piece a brilliant move gives up.
func offered(before, after *chess.Position, played chess.Move) (chess.Piece, bool) {
	mover := before.SideToMove()
	was := offers(before, mover, chess.NoSquare, 0)
	now := offers(after, mover, played.To(), capturedBy(before, played))
	if len(now) < len(was) && !after.InCheck() {
		return 0, false // a piece went to safety
	}
	best, found := chess.Piece(0), false
	for sq := range now {
		if sq != played.To() && was[sq] {
			continue
		}
		p, _, _ := after.PieceAt(sq)
		if !found || pieceValue[p] > pieceValue[best] {
			best, found = p, true
		}
	}
	return best, found
}

// offers is the set of squares where side's pieces (no pawns, no king) can
// be taken for at least offerFloor. banked is what the move that just landed
// on landed captured: already won, it counts against the piece standing there.
func offers(pos *chess.Position, side chess.Color, landed chess.Square, banked float64) map[chess.Square]bool {
	out := map[chess.Square]bool{}
	for sq := chess.Square(0); sq < 64; sq++ {
		piece, color, ok := pos.PieceAt(sq)
		if !ok || color != side || piece == chess.Pawn || piece == chess.King {
			continue
		}
		gain := takeGain(pos, sq)
		if sq == landed {
			gain -= banked
		}
		if gain >= offerFloor {
			out[sq] = true
		}
	}
	return out
}

// takesFree reports a capture of a piece nobody defends.
func takesFree(before *chess.Position, played chess.Move) bool {
	if capturedBy(before, played) == 0 {
		return false
	}
	to := played.To()
	if played.IsEnPassant() {
		return false
	}
	owner := before.SideToMove().Opposite()
	return uint64(before.AttackersTo(to, before.Occupied()))&uint64(before.ColorBB(owner)) == 0
}

// capturedBy is the value of what the move takes, read before it's played.
func capturedBy(before *chess.Position, played chess.Move) float64 {
	if played.IsEnPassant() {
		return pieceValue[chess.Pawn]
	}
	if p, _, ok := before.PieceAt(played.To()); ok {
		return pieceValue[p]
	}
	return 0
}

// takeGain is what the opponent wins (pawns) by taking the piece on sq with
// their cheapest attacker: the piece, less that attacker if the square is
// defended. A light exchange count: asked only "is this a real offer".
func takeGain(pos *chess.Position, sq chess.Square) float64 {
	piece, side, _ := pos.PieceAt(sq)
	all := uint64(pos.AttackersTo(sq, pos.Occupied()))
	attackers := all & uint64(pos.ColorBB(side.Opposite()))
	if attackers == 0 {
		return 0
	}
	defended := all&uint64(pos.ColorBB(side))&^bbOf(sq) != 0
	if defended {
		// A king can't take a defended piece.
		attackers &^= uint64(pos.PieceBB(chess.King))
	}
	if attackers == 0 {
		return 0
	}
	cheapest := math.Inf(1)
	for a := attackers; a != 0; a &= a - 1 {
		p, _, _ := pos.PieceAt(chess.Square(bits.TrailingZeros64(a)))
		cheapest = math.Min(cheapest, pieceValue[p])
	}
	if defended {
		return pieceValue[piece] - cheapest
	}
	return pieceValue[piece]
}

// MaterialGivenUp is the net material, in pawns, the mover hands over if the
// opponent takes on the destination square. Positive means the mover came out
// down material.
//
// It is a light static exchange evaluation: what was captured, minus what the
// cheapest attacker wins, plus what comes back if the square is defended. Full
// SEE would be more accurate on long exchange sequences, but this is only ever
// asked "was that a real sacrifice", and it answers that.
func MaterialGivenUp(before, after *chess.Position, m chess.Move) float64 {
	to := m.To()
	moved, movedColor, ok := after.PieceAt(to)
	if !ok {
		return 0
	}

	// What the move captured, valued from the position before it.
	var capturedValue float64
	if p, _, ok := before.PieceAt(to); ok {
		capturedValue = pieceValue[p]
	} else if m.IsEnPassant() {
		capturedValue = pieceValue[chess.Pawn]
	}

	// The cheapest enemy piece that can take on the square.
	them := movedColor.Opposite()
	attackers := after.AttackersTo(to, after.Occupied()) & after.ColorBB(them)
	if attackers == 0 {
		return 0
	}
	cheapest := math.Inf(1)
	for _, p := range []chess.Piece{chess.Pawn, chess.Knight, chess.Bishop, chess.Rook, chess.Queen, chess.King} {
		if attackers&after.PieceBB(p) != 0 {
			cheapest = pieceValue[p]
			break
		}
	}
	if math.IsInf(cheapest, 1) {
		return 0
	}

	// If we defend the square we win the attacker back.
	var recapture float64
	defenders := after.AttackersTo(to, after.Occupied()) & after.ColorBB(movedColor)
	if defenders&^bbOf(to) != 0 {
		recapture = cheapest
	}
	return pieceValue[moved] - capturedValue - recapture
}

// bbOf is the single-square bitboard for sq, used to exclude the moved piece
// from its own defender set.
func bbOf(sq chess.Square) uint64 { return 1 << uint(sq) }
