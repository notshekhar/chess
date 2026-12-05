package chess

import "math/bits"

// Attack tables. Sliding pieces use hyperbola quintessence on the diagonal,
// anti-diagonal and file (the o ^ (o - 2r) trick, mirrored via byte swap), and
// a small lookup table on the rank, where a byte swap cannot reverse the
// occupancy. Everything is built once at init.
var (
	knightAttacks [64]bitboard
	kingAttacks   [64]bitboard
	pawnAttacks   [2][64]bitboard

	diagMask     [64]bitboard // a1-h8 direction, excluding the square itself
	antiDiagMask [64]bitboard // a8-h1 direction
	fileMaskOf   [64]bitboard
	rankAttacks  [64][64]bitboard // [square][6-bit inner rank occupancy]

	betweenBB [64][64]bitboard // squares strictly between, 0 if not aligned
	lineBB    [64][64]bitboard // the whole line through both, 0 if not aligned
)

func init() {
	buildLeapers()
	buildSlidingMasks()
	buildRankAttacks()
	buildBetweenAndLine()
}

// shift moves a bitboard by a file/rank delta, dropping squares that wrap.
func shift(b bitboard, df, dr int) bitboard {
	var out bitboard
	for b != 0 {
		s := popLSB(&b)
		f, r := s.File()+df, s.Rank()+dr
		if f >= 0 && f < 8 && r >= 0 && r < 8 {
			out |= bb(SquareAt(f, r))
		}
	}
	return out
}

func buildLeapers() {
	knightSteps := [8][2]int{{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}
	kingSteps := [8][2]int{{0, 1}, {1, 1}, {1, 0}, {1, -1}, {0, -1}, {-1, -1}, {-1, 0}, {-1, 1}}
	for s := Square(0); s < 64; s++ {
		one := bb(s)
		for _, d := range knightSteps {
			knightAttacks[s] |= shift(one, d[0], d[1])
		}
		for _, d := range kingSteps {
			kingAttacks[s] |= shift(one, d[0], d[1])
		}
		pawnAttacks[White][s] = shift(one, -1, 1) | shift(one, 1, 1)
		pawnAttacks[Black][s] = shift(one, -1, -1) | shift(one, 1, -1)
	}
}

func buildSlidingMasks() {
	for s := Square(0); s < 64; s++ {
		f, r := s.File(), s.Rank()
		fileMaskOf[s] = fileMask(f) &^ bb(s)
		for i := 1; i < 8; i++ {
			for _, d := range [4][2]int{{1, 1}, {-1, -1}, {1, -1}, {-1, 1}} {
				nf, nr := f+d[0]*i, r+d[1]*i
				if nf < 0 || nf > 7 || nr < 0 || nr > 7 {
					continue
				}
				t := bb(SquareAt(nf, nr))
				if d[0] == d[1] {
					diagMask[s] |= t
				} else {
					antiDiagMask[s] |= t
				}
			}
		}
	}
}

// buildRankAttacks enumerates every occupancy of the six inner squares of a
// rank. Edge squares never change the result, so they are left out of the index.
func buildRankAttacks() {
	for s := Square(0); s < 64; s++ {
		f, r := s.File(), s.Rank()
		for occ := 0; occ < 64; occ++ {
			// Expand the 6-bit index back into files 1..6 of this rank.
			inner := bitboard(occ) << 1
			var attacks bitboard
			for _, step := range [2]int{1, -1} {
				for nf := f + step; nf >= 0 && nf < 8; nf += step {
					attacks |= bb(SquareAt(nf, r))
					if inner&(1<<uint(nf)) != 0 {
						break
					}
				}
			}
			rankAttacks[s][occ] = attacks
		}
	}
}

func buildBetweenAndLine() {
	for a := Square(0); a < 64; a++ {
		for b := Square(0); b < 64; b++ {
			if a == b {
				continue
			}
			df, dr := b.File()-a.File(), b.Rank()-a.Rank()
			var sf, sr int
			switch {
			case df == 0 && dr != 0:
				sr = sign(dr)
			case dr == 0 && df != 0:
				sf = sign(df)
			case abs(df) == abs(dr):
				sf, sr = sign(df), sign(dr)
			default:
				continue // not aligned
			}
			// Walk from a to b, collecting the squares in between.
			var mid bitboard
			for f, r := a.File()+sf, a.Rank()+sr; f != b.File() || r != b.Rank(); f, r = f+sf, r+sr {
				mid |= bb(SquareAt(f, r))
			}
			betweenBB[a][b] = mid
			// The full line extends past both ends.
			line := bb(a) | bb(b) | mid
			for f, r := a.File()-sf, a.Rank()-sr; f >= 0 && f < 8 && r >= 0 && r < 8; f, r = f-sf, r-sr {
				line |= bb(SquareAt(f, r))
			}
			for f, r := b.File()+sf, b.Rank()+sr; f >= 0 && f < 8 && r >= 0 && r < 8; f, r = f+sf, r+sr {
				line |= bb(SquareAt(f, r))
			}
			lineBB[a][b] = line
		}
	}
}

func sign(x int) int {
	if x > 0 {
		return 1
	}
	if x < 0 {
		return -1
	}
	return 0
}

func abs(x int) int {
	if x < 0 {
		return -x
	}
	return x
}

// hyperbola computes sliding attacks along one masked line through s.
// Reversing the occupancy with a byte swap turns the "subtract twice the
// slider" carry trick into attacks in the negative direction too.
func hyperbola(occ, mask bitboard, s Square) bitboard {
	r := bb(s)
	o := occ & mask
	forward := o - 2*r
	reverse := bits.ReverseBytes64(bits.ReverseBytes64(o) - 2*bits.ReverseBytes64(r))
	return (forward ^ reverse) & mask
}

// BishopAttacks returns the squares a bishop on s attacks given occupancy occ.
func BishopAttacks(s Square, occ bitboard) bitboard {
	return hyperbola(occ, diagMask[s], s) | hyperbola(occ, antiDiagMask[s], s)
}

// RookAttacks returns the squares a rook on s attacks given occupancy occ.
func RookAttacks(s Square, occ bitboard) bitboard {
	idx := (occ >> uint(8*s.Rank()+1)) & 63
	return hyperbola(occ, fileMaskOf[s], s) | rankAttacks[s][idx]
}

// QueenAttacks returns the squares a queen on s attacks given occupancy occ.
func QueenAttacks(s Square, occ bitboard) bitboard {
	return BishopAttacks(s, occ) | RookAttacks(s, occ)
}

// KnightAttacks returns the squares a knight on s attacks.
func KnightAttacks(s Square) bitboard { return knightAttacks[s] }

// KingAttacks returns the squares a king on s attacks.
func KingAttacks(s Square) bitboard { return kingAttacks[s] }

// PawnAttacks returns the squares a pawn of colour c on s attacks.
func PawnAttacks(c Color, s Square) bitboard { return pawnAttacks[c][s] }
