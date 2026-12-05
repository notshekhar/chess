package server

import (
	"context"

	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/review"
)

// reviewDepth trades speed for trust: depth 16 rates a 40-move game in well
// under a minute on an M-series Mac, and its verdicts rarely change deeper.
const reviewDepth = 16

type reviewParams struct {
	StartFEN string   `json:"startFen"`
	Moves    []string `json:"moves"`
}

// reviewSink forwards results as events tagged with the review's id, so the
// app can drop results that belong to a game it has since replaced.
type reviewSink struct {
	id  int
	out *writer
}

func (s reviewSink) Position(p review.PositionResult) {
	s.out.emit("reviewPosition", map[string]any{"review": s.id, "index": p.Index, "eval": p.Eval, "best": p.Best})
}

func (s reviewSink) Move(m review.MoveResult) {
	s.out.emit("reviewMove", map[string]any{"review": s.id, "index": m.Index, "class": m.Class, "best": m.Best, "accuracy": m.Accuracy, "idea": m.Idea})
}

func runReview(ctx context.Context, e *engine.Engine, id int, p reviewParams, out *writer) {
	sum, err := review.Run(ctx, e, p.StartFEN, p.Moves, reviewDepth, reviewSink{id: id, out: out})
	switch {
	case ctx.Err() != nil:
	case err != nil:
		out.emit("reviewError", map[string]any{"review": id, "error": err.Error()})
	default:
		out.emit("reviewDone", map[string]any{"review": id, "accuracy": sum.Accuracy, "counts": sum.Counts})
	}
}
