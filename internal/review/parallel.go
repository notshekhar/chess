package review

import (
	"context"
	"sync"
	"sync/atomic"

	"github.com/notshekhar/chess/internal/chess"
)

// blockSize is how many consecutive positions one engine takes at a time.
// Neighbouring positions share most of their search tree, so an engine that
// keeps to a run of them reuses its hash; small blocks still spread the work
// evenly across fast and slow cores.
const blockSize = 6

type outcome struct {
	s   searched
	err error
}

// searchAll searches every position, spread over the engines in pool, and
// hands back one channel per position that yields its result, so the caller
// can read them in order while later ones are still being searched. wait
// returns once every engine is idle again, so none is still busy when the
// next review starts.
func searchAll(ctx context.Context, pool []Analyzer, memo *Memo, positions []chess.Position, depth int) (results []chan outcome, wait func()) {
	results = make([]chan outcome, len(positions))
	for i := range results {
		results[i] = make(chan outcome, 1)
	}
	var next atomic.Int64
	var wg sync.WaitGroup
	for _, a := range pool {
		wg.Add(1)
		go func() {
			defer wg.Done()
			searchBlocks(ctx, a, memo, positions, depth, &next, results)
		}()
	}
	return results, wg.Wait
}

// searchBlocks takes the next block of positions until none are left. Each
// engine's first search starts a new game, clearing what it knew before.
func searchBlocks(ctx context.Context, a Analyzer, memo *Memo, positions []chess.Position, depth int, next *atomic.Int64, results []chan outcome) {
	first := true
	for {
		start := int(next.Add(1)-1) * blockSize
		if start >= len(positions) || ctx.Err() != nil {
			return
		}
		for i := start; i < min(start+blockSize, len(positions)); i++ {
			fen := positions[i].FEN()
			if s, ok := memo.get(fen, depth); ok {
				results[i] <- outcome{s, nil}
				continue
			}
			s, err := search(ctx, a, positions[i], depth, first)
			first = false
			results[i] <- outcome{s, err}
			if err != nil {
				return
			}
			memo.put(fen, depth, s)
		}
	}
}
