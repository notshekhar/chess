package server

import (
	"context"
	"time"

	"github.com/notshekhar/chess/internal/chess"
	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/game"
)

// liveInterval caps analysis events at ~12 a second: smooth for the eval bar,
// light on the pipe and on SwiftUI.
const liveInterval = 80 * time.Millisecond

type analyseParams struct {
	FEN     string `json:"fen"`
	MultiPV int    `json:"multipv"`
	Depth   int    `json:"depth"`
	Engine  string `json:"engine"` // an engines id; "" for the installed Stockfish
}

// Analysis is one snapshot of the live search. Scores are from White's view.
type Analysis struct {
	FEN    string     `json:"fen"`
	Engine string     `json:"engine"` // the engines id searching
	Depth  int        `json:"depth"`
	Nodes  int64      `json:"nodes"`
	NPS    int64      `json:"nps"`
	Done   bool       `json:"done"`
	Lines  []LiveLine `json:"lines"`
}

// LiveLine is one principal variation.
type LiveLine struct {
	Rank int      `json:"rank"`
	CP   int      `json:"cp"`
	Mate int      `json:"mate"`
	PV   []string `json:"pv"`
	SAN  []string `json:"san"`
}

// analyse searches one position until depth, pushing snapshots as it deepens.
func analyse(ctx context.Context, e *engine.Engine, p analyseParams, out *writer) {
	pos, err := chess.ParseFEN(p.FEN)
	if err != nil {
		out.emit("analysisError", map[string]string{"fen": p.FEN, "error": err.Error()})
		return
	}
	flip := pos.SideToMove() == chess.Black
	lines := map[int]engine.Line{}
	var last time.Time
	onLine := func(l engine.Line) {
		lines[l.Rank] = l
		if l.Rank == p.MultiPV && time.Since(last) >= liveInterval {
			last = time.Now()
			out.emit("analysis", snapshot(p, lines, flip, false))
		}
	}
	res, err := e.Analyze(ctx, p.FEN, engine.Options{MultiPV: p.MultiPV, Depth: p.Depth}, onLine)
	if err != nil || ctx.Err() != nil {
		return
	}
	final := map[int]engine.Line{}
	for _, l := range res.Lines {
		final[l.Rank] = l
	}
	out.emit("analysis", snapshot(p, final, flip, true))
}

func snapshot(p analyseParams, lines map[int]engine.Line, flip, done bool) Analysis {
	fen := p.FEN
	a := Analysis{FEN: fen, Engine: p.Engine, Done: done, Lines: make([]LiveLine, 0, len(lines))}
	for rank := 1; rank <= len(lines); rank++ {
		l, ok := lines[rank]
		if !ok {
			break
		}
		cp, mate := l.Score, l.Mate
		if flip {
			cp, mate = -cp, -mate
		}
		a.Lines = append(a.Lines, LiveLine{Rank: rank, CP: cp, Mate: mate, PV: l.PV, SAN: game.SANLine(fen, l.PV)})
		if rank == 1 {
			a.Depth, a.Nodes, a.NPS = l.Depth, l.Nodes, l.NPS
		}
	}
	return a
}
