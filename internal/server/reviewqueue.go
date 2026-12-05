package server

import (
	"context"
	"slices"
	"sync"
)

// reviewQueue runs reviews one at a time, each with every review engine, so
// a review keeps going when the app shows another game. A new review is put
// first in line (it's the game on screen) but never stops the one running.
type reviewQueue struct {
	mu      sync.Mutex
	waiting []queuedReview
	running *runningReview
}

type queuedReview struct {
	id  int
	run func(ctx context.Context)
}

type runningReview struct {
	id     int
	cancel context.CancelFunc
	done   chan struct{}
}

// add queues a review and starts it at once if nothing is running.
func (q *reviewQueue) add(id int, run func(ctx context.Context)) {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.waiting = append([]queuedReview{{id, run}}, q.waiting...)
	q.startNextLocked()
}

// cancel drops one review, waiting or running.
func (q *reviewQueue) cancel(id int) {
	q.mu.Lock()
	q.waiting = slices.DeleteFunc(q.waiting, func(r queuedReview) bool { return r.id == id })
	r := q.running
	q.mu.Unlock()
	if r != nil && r.id == id {
		r.cancel()
		<-r.done
	}
}

// stop drops every review and waits for the running one to end.
func (q *reviewQueue) stop() {
	q.mu.Lock()
	q.waiting = nil
	r := q.running
	q.mu.Unlock()
	if r != nil {
		r.cancel()
		<-r.done
	}
}

func (q *reviewQueue) startNextLocked() {
	if q.running != nil || len(q.waiting) == 0 {
		return
	}
	next := q.waiting[0]
	q.waiting = q.waiting[1:]
	ctx, cancel := context.WithCancel(context.Background())
	r := &runningReview{id: next.id, cancel: cancel, done: make(chan struct{})}
	q.running = r
	go func() {
		next.run(ctx)
		cancel()
		q.mu.Lock()
		q.running = nil
		q.startNextLocked()
		q.mu.Unlock()
		close(r.done)
	}()
}
