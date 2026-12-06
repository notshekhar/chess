package server

import "testing"

func TestReviewDepthIsKeptInRange(t *testing.T) {
	cases := map[int]int{0: reviewDepth, 14: 14, 3: minReviewDepth, 60: maxReviewDepth}
	for asked, want := range cases {
		if got := (reviewParams{Depth: asked}).depth(); got != want {
			t.Errorf("depth %d: got %d, want %d", asked, got, want)
		}
	}
}
