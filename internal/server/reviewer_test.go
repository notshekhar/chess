package server

import (
	"bytes"
	"strings"
	"testing"

	"github.com/notshekhar/chess/internal/review"
)

// The app's plain-ratings setting needs each move's engine-only grade on
// the wire next to its verdict.
func TestReviewMoveCarriesThePlainGrade(t *testing.T) {
	var buf bytes.Buffer
	reviewSink{id: 7, out: newWriter(&buf)}.Move(review.MoveResult{Index: 3, Class: review.Brilliant, Raw: review.Best})
	got := buf.String()
	for _, want := range []string{`"class":"brilliant"`, `"raw":"best"`} {
		if !strings.Contains(got, want) {
			t.Errorf("reviewMove %s lacks %s", got, want)
		}
	}
}
