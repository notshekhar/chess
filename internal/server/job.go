package server

import (
	"context"
	"sync"
)

// job runs at most one background task at a time. Starting a new one cancels
// the old and waits for it to finish, so a replaced task can never emit after
// its replacement has started.
type job struct {
	mu     sync.Mutex
	cancel context.CancelFunc
	done   chan struct{}
}

func (j *job) start(run func(ctx context.Context)) {
	j.mu.Lock()
	defer j.mu.Unlock()
	j.stopLocked()
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	j.cancel, j.done = cancel, done
	go func() {
		defer close(done)
		run(ctx)
	}()
}

func (j *job) stop() {
	j.mu.Lock()
	defer j.mu.Unlock()
	j.stopLocked()
}

func (j *job) stopLocked() {
	if j.cancel == nil {
		return
	}
	j.cancel()
	<-j.done
	j.cancel, j.done = nil, nil
}
