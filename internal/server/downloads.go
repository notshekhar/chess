package server

import (
	"context"
	"fmt"
	"sync"
	"time"

	"github.com/notshekhar/chess/internal/engines"
)

// progressInterval spaces download progress events: often enough for a
// moving bar, without flooding the pipe with one per network read.
const progressInterval = 100 * time.Millisecond

type engineParams struct {
	ID string `json:"id"`
}

// installEngine downloads an engine (or its newest build), reporting
// engineProgress events, and answers with its status once it runs.
func (s *Server) installEngine(p engineParams) (any, error) {
	ctx, done, err := s.downloads.begin(p.ID)
	if err != nil {
		return nil, err
	}
	defer done()
	var last time.Time
	report := func(got, total int64) {
		if time.Since(last) >= progressInterval || got == total {
			last = time.Now()
			s.out.emit("engineProgress", map[string]any{"id": p.ID, "done": got, "total": total})
		}
	}
	st, err := s.installer.Install(ctx, p.ID, report)
	if err != nil {
		return nil, err
	}
	s.forget(p.ID)
	return st, nil
}

func (s *Server) removeEngine(p engineParams) (any, error) {
	e, ok := engines.Find(p.ID)
	if !ok {
		return nil, fmt.Errorf("unknown engine %q", p.ID)
	}
	s.forget(p.ID)
	if err := s.store.Remove(p.ID); err != nil {
		return nil, err
	}
	return s.store.Status(e), nil
}

// downloads are the engines downloading now, one download per engine.
type downloads struct {
	mu      sync.Mutex
	running map[string]context.CancelFunc
}

func (d *downloads) begin(id string) (ctx context.Context, done func(), err error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.running[id] != nil {
		return nil, nil, fmt.Errorf("%s is already downloading", id)
	}
	if d.running == nil {
		d.running = map[string]context.CancelFunc{}
	}
	ctx, cancel := context.WithCancel(context.Background())
	d.running[id] = cancel
	return ctx, func() {
		cancel()
		d.mu.Lock()
		delete(d.running, id)
		d.mu.Unlock()
	}, nil
}

// cancel stops a download; what was there before stays.
func (d *downloads) cancel(id string) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if cancel := d.running[id]; cancel != nil {
		cancel()
	}
}

// stop cancels every download, when the app quits.
func (d *downloads) stop() {
	d.mu.Lock()
	defer d.mu.Unlock()
	for _, cancel := range d.running {
		cancel()
	}
}
