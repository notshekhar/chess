package server

import (
	"context"
	"slices"
	"sync"
	"testing"
	"time"
)

// The newest review runs first and pauses the one running, which goes back
// in line right after it; a cancelled one never runs.
func TestReviewQueueOrder(t *testing.T) {
	var q reviewQueue
	var mu sync.Mutex
	var ran []int
	release := make(chan struct{})
	finished := make(chan struct{}, 4)
	// Each review holds until released; a paused one returns early and is run again later.
	review := func(id int) func(context.Context) {
		return func(ctx context.Context) {
			select {
			case <-release:
			case <-ctx.Done():
			}
			// Paused (even if the release came too): it runs again later.
			if ctx.Err() != nil {
				return
			}
			mu.Lock()
			ran = append(ran, id)
			mu.Unlock()
			finished <- struct{}{}
		}
	}
	for id := 1; id <= 4; id++ {
		q.add(id, review(id))
	}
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
	if want := []int{4, 2, 1}; !slices.Equal(ran, want) {
		t.Errorf("ran %v, want %v", ran, want)
	}
}

// Cancelling the running review stops it and the next one starts.
func TestReviewQueueCancelRunning(t *testing.T) {
	var q reviewQueue
	stopped := make(chan struct{})
	next := make(chan struct{})
	q.add(1, func(ctx context.Context) { <-ctx.Done(); close(stopped) })
	q.cancel(1)
	q.add(2, func(context.Context) { close(next) })
	for _, ch := range []chan struct{}{stopped, next} {
		select {
		case <-ch:
		case <-time.After(2 * time.Second):
			t.Fatal("cancel didn't move the queue on")
		}
	}
}
