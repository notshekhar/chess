package server

import (
	"context"

	"github.com/notshekhar/chess/internal/review"
)

// reviewDepth is deep for trustworthy verdicts; reviewWorkers engines in
// parallel keep it to about a minute for a long game.
const reviewDepth = 18

type reviewParams struct {
	StartFEN    string   `json:"startFen"`
	Moves       []string `json:"moves"`
	TimeControl string   `json:"timeControl"` // the PGN tag, for the game-rating model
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
	s.out.emit("reviewMove", map[string]any{"review": s.id, "index": m.Index, "class": m.Class, "raw": m.Raw, "best": m.Best, "accuracy": m.Accuracy, "idea": m.Idea})
}

func runReview(ctx context.Context, pool []review.Analyzer, memo *review.Memo, id int, p reviewParams, out *writer) {
	sum, err := review.Run(ctx, pool, memo, p.StartFEN, p.Moves, reviewDepth, review.SpeedOf(p.TimeControl), reviewSink{id: id, out: out})
	switch {
	case ctx.Err() != nil:
	case err != nil:
		out.emit("reviewError", map[string]any{"review": id, "error": err.Error()})
	default:
		out.emit("reviewDone", map[string]any{"review": id, "accuracy": sum.Accuracy, "counts": sum.Counts, "plainCounts": sum.PlainCounts, "rating": sum.Rating})
	}
}
