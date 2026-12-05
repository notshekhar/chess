package server

import (
	"context"
	"slices"
	"sync"
	"testing"
	"time"
)

// A running review is never stopped by a new one; newer ones go first after
// it, and a cancelled one never runs.
func TestReviewQueueOrder(t *testing.T) {
	var q reviewQueue
	var mu sync.Mutex
	var ran []int
	release := make(chan struct{})
	finished := make(chan struct{}, 4)
	review := func(id int, hold bool) func(context.Context) {
		return func(ctx context.Context) {
			if hold {
				<-release
			}
			mu.Lock()
			ran = append(ran, id)
			mu.Unlock()
			finished <- struct{}{}
		}
	}
	q.add(1, review(1, true))
	q.add(2, review(2, false))
	q.add(3, review(3, false))
	q.add(4, review(4, false))
	q.cancel(3)
	close(release)
	for range 3 {
		select {
		case <-finished:
		case <-time.After(2 * time.Second):
			t.Fatal("reviews stalled")
		}
	}
	mu.Lock()
	defer mu.Unlock()
	if want := []int{1, 4, 2}; !slices.Equal(ran, want) {
		t.Errorf("ran %v, want %v", ran, want)
	}
}

// Cancelling the running review stops it and the next one starts.
func TestReviewQueueCancelRunning(t *testing.T) {
	var q reviewQueue
	stopped := make(chan struct{})
	next := make(chan struct{})
	q.add(1, func(ctx context.Context) { <-ctx.Done(); close(stopped) })
	q.add(2, func(context.Context) { close(next) })
	q.cancel(1)
	for _, ch := range []chan struct{}{stopped, next} {
		select {
		case <-ch:
		case <-time.After(2 * time.Second):
			t.Fatal("cancel didn't move the queue on")
		}
	}
}
