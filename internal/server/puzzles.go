package server

import (
	"math/rand/v2"

	"github.com/notshekhar/chess/internal/puzzle"
)

// nextPuzzle picks a random unseen puzzle near the player's puzzle rating.
func nextPuzzle(q puzzle.Query) (any, error) {
	set, err := puzzle.Shipped()
	if err != nil {
		return nil, err
	}
	return set.Next(q, rand.IntN)
}

// dailyPuzzle is the day's puzzle; the app names the day, so it follows the user's clock.
func dailyPuzzle(p struct{ Day string }) (any, error) {
	set, err := puzzle.Shipped()
	if err != nil {
		return nil, err
	}
	return set.Daily(p.Day), nil
}
