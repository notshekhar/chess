package review

import "testing"

// The same evals give the same game ratings as the Python the model was
// fitted with (1724 and 2060 there, with unrounded coefficients).
func TestGameRatingMatchesTheFit(t *testing.T) {
	evals := []int{20, 35, -10, 60, 40, 180, 150, -90, -120, 300, 280, 1000, 1000, 1000}
	var white, black ratingInput
	for i := 1; i < len(evals); i++ {
		before, after := Eval{CP: evals[i-1]}, Eval{CP: evals[i]}
		if i%2 == 1 {
			white.add(before, after, true)
		} else {
			black.add(before, after, false)
		}
	}
	if white.n != 6 || black.n != 5 {
		t.Fatalf("judged %d and %d moves, want 6 and 5 (the decided one skipped)", white.n, black.n)
	}
	for _, c := range []struct {
		got, want int
	}{{white.estimate(Rapid, 40), 1724}, {black.estimate(Rapid, 40), 2060}} {
		if c.got < c.want-1 || c.got > c.want+1 {
			t.Errorf("game rating %d, want %d", c.got, c.want)
		}
	}
	if (ratingInput{n: minRatedMoves - 1}).estimate(Blitz, 10) != 0 {
		t.Error("a side with too few moves got a rating")
	}
}

func TestSpeedOfTimeControl(t *testing.T) {
	cases := map[string]Speed{"60": Bullet, "120+1": Bullet, "180+2": Blitz, "600": Rapid, "900+10": Rapid,
		"1800": Classical, "1/259200": Classical, "": Blitz, "-": Blitz}
	for tag, want := range cases {
		if got := SpeedOf(tag); got != want {
			t.Errorf("SpeedOf(%q) = %d, want %d", tag, got, want)
		}
	}
}
