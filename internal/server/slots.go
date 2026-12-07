package server

import (
	"errors"

	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/engines"
	"github.com/notshekhar/chess/internal/review"
)

// slot is one engine process the server keeps, and which engine it runs.
// Asking a slot for another engine replaces its process.
type slot struct {
	eng *engine.Engine
	id  string
	// stale: the engine was updated or removed since this process started.
	stale bool
}

func (sl *slot) close() {
	if sl.eng != nil {
		sl.eng.Close()
	}
	*sl = slot{}
}

var errNoStockfish = errors.New("stockfish not found (brew install stockfish)")

// resolve is the engine to run for id: the installed Stockfish when id is
// empty, unknown, or not downloaded (an app with a pick from a removed
// engine still gets an engine).
func (s *Server) resolve(id string) (string, error) {
	if _, ok := s.store.Command(id); ok {
		return id, nil
	}
	if _, ok := s.store.Command(engines.System); ok {
		return engines.System, nil
	}
	return "", errNoStockfish
}

// start returns the process in sl, starting it on first use or when it
// runs another engine than id.
func (s *Server) start(sl *slot, id string, threads, hashMB int) (*engine.Engine, error) {
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	return s.startLocked(sl, id, threads, hashMB)
}

func (s *Server) startLocked(sl *slot, id string, threads, hashMB int) (*engine.Engine, error) {
	if sl.eng != nil && sl.id == id && !sl.stale {
		return sl.eng, nil
	}
	argv, ok := s.store.Command(id)
	if !ok {
		return nil, errNoStockfish
	}
	e, err := engine.StartCommand(argv, threads, hashMB)
	if err != nil {
		return nil, err
	}
	sl.close()
	*sl = slot{eng: e, id: id}
	return e, nil
}

// reviewPool starts the review's engines for id: one process per worker,
// each searching its own run of positions on one thread. Only a running
// review asks for it, one review at a time, so replacing the pool never
// pulls an engine from under a search.
func (s *Server) reviewPool(id string) ([]review.Analyzer, error) {
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	if len(s.reviewEngs) == 0 {
		s.reviewEngs = make([]slot, reviewWorkers())
	}
	pool := make([]review.Analyzer, len(s.reviewEngs))
	for i := range s.reviewEngs {
		e, err := s.startLocked(&s.reviewEngs[i], id, 1, reviewHashMB)
		if err != nil {
			return nil, err
		}
		pool[i] = e
	}
	return pool, nil
}

// memo is the finished searches of one engine: another engine's evals
// aren't this one's.
func (s *Server) memo(id string) *review.Memo {
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	if s.memos[id] == nil {
		s.memos[id] = review.NewMemo()
	}
	return s.memos[id]
}

// forget drops what the server kept of an engine that was just updated or
// removed: the live search on it stops (the app asks again), the review
// pool restarts on next use, and its remembered searches go.
func (s *Server) forget(id string) {
	s.engineMu.Lock()
	onLive := s.liveEng.id == id
	s.engineMu.Unlock()
	if onLive {
		s.live.stop()
	}
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	if s.liveEng.id == id {
		s.liveEng.close()
	}
	for i := range s.reviewEngs {
		if s.reviewEngs[i].id == id {
			s.reviewEngs[i].stale = true
		}
	}
	delete(s.memos, id)
}

func (s *Server) closeEngines() {
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	s.liveEng.close()
	s.botEng.close()
	for i := range s.reviewEngs {
		s.reviewEngs[i].close()
	}
}
