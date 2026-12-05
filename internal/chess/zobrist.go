package chess

// Zobrist hashing. Keys are generated from a fixed seed so a book built on one
// machine is readable on another, and so the hash is stable across releases.
var (
	zPiece    [2][6][64]uint64
	zCastling [16]uint64
	zEnPassa  [8]uint64
	zSideMove uint64
)

func init() {
	rng := splitmix64(0x9E3779B97F4A7C15)
	for c := 0; c < 2; c++ {
		for p := 0; p < 6; p++ {
			for s := 0; s < 64; s++ {
				zPiece[c][p][s] = rng()
			}
		}
	}
	for i := range zCastling {
		zCastling[i] = rng()
	}
	for i := range zEnPassa {
		zEnPassa[i] = rng()
	}
	zSideMove = rng()
}

// splitmix64 is a small, well-distributed generator; it only has to fill the
// tables once, so speed is irrelevant and reproducibility is everything.
func splitmix64(seed uint64) func() uint64 {
	state := seed
	return func() uint64 {
		state += 0x9E3779B97F4A7C15
		z := state
		z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9
		z = (z ^ (z >> 27)) * 0x94D049BB133111EB
		return z ^ (z >> 31)
	}
}
