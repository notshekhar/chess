package server

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"runtime"
	"sync"

	"github.com/notshekhar/chess/internal/bot"
	"github.com/notshekhar/chess/internal/chesscom"
	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/game"
	"github.com/notshekhar/chess/internal/lichess"
	"github.com/notshekhar/chess/internal/review"
)

// Version is reported to the app in hello.
const Version = "0.1.0"

// maxLine bounds one request; a long PGN with clocks is a few hundred KB.
const maxLine = 16 << 20

// Server owns up to three Stockfish processes: one for the live analysis of
// the board, one for the game review, so a review never stalls the eval bar,
// and one for a bot opponent.
type Server struct {
	stockfish string
	out       *writer
	chesscom  *chesscom.Client
	lichess   *lichess.Client

	engineMu   sync.Mutex
	liveEng    *engine.Engine
	reviewEngs []*engine.Engine
	botEng     *engine.Engine
	botMu      sync.Mutex

	live       job
	reviews    reviewQueue
	reviewMemo *review.Memo // searches every review shares, so a re-review only searches what's new
	nextReview int
}

// New makes a server that will run the Stockfish binary at path.
func New(path string, w io.Writer) *Server {
	return &Server{stockfish: path, out: newWriter(w), chesscom: chesscom.New(), lichess: lichess.New()}
}

// Serve answers requests until r ends, which is how it learns the app has
// quit; then it stops both engines so nothing outlives the app.
func (s *Server) Serve(r io.Reader) error {
	defer s.close()
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 0, 64<<10), maxLine)
	for sc.Scan() {
		var req request
		if err := json.Unmarshal(sc.Bytes(), &req); err != nil {
			s.out.write(response{Error: "bad request: " + err.Error()})
			continue
		}
		if slow[req.Method] {
			go s.answer(req)
		} else {
			s.answer(req)
		}
	}
	return sc.Err()
}

// slow methods wait on the network or a bot's search, so they answer from their own goroutine
// and never hold up the board's requests behind them.
var slow = map[string]bool{"chesscomGames": true, "gameByLink": true, "lichessGames": true, "botMove": true, "botDraw": true}

func (s *Server) answer(req request) {
	result, err := s.dispatch(req)
	if err != nil {
		s.out.write(response{ID: req.ID, Error: err.Error()})
		return
	}
	if later, ok := result.(afterReply); ok {
		s.out.write(response{ID: req.ID, Result: later.result})
		later.start()
		return
	}
	s.out.write(response{ID: req.ID, Result: result})
}

// afterReply is a result whose work starts only once the reply is out: a
// job's events carry the id the reply names, and the app drops events for an
// id it hasn't been told yet.
type afterReply struct {
	result any
	start  func()
}

func (s *Server) dispatch(req request) (any, error) {
	switch req.Method {
	case "hello":
		return s.hello()
	case "load":
		return decodeAnd(req.Params, func(p struct{ Text string }) (any, error) { return game.Load(p.Text) })
	case "inspect":
		return decodeAnd(req.Params, func(p struct {
			FEN, Before string
			History     []string
		}) (any, error) {
			return game.InspectGame(p.FEN, p.Before, p.History)
		})
	case "play":
		return decodeAnd(req.Params, func(p struct{ FEN, UCI string }) (any, error) { return game.Play(p.FEN, p.UCI) })
	case "analyse":
		return decodeAnd(req.Params, s.startAnalysis)
	case "stop":
		s.live.stop()
		return struct{}{}, nil
	case "review":
		return decodeAnd(req.Params, s.startReview)
	case "cancelReview":
		// One review by its id; with none, every review.
		return decodeAnd(req.Params, func(p struct{ Review int }) (any, error) {
			if p.Review == 0 {
				s.reviews.stop()
			} else {
				s.reviews.cancel(p.Review)
			}
			return struct{}{}, nil
		})
	case "bots":
		return bot.Levels, nil
	case "botMove":
		return decodeAnd(req.Params, s.botMove)
	case "botDraw":
		return decodeAnd(req.Params, s.botDraw)
	case "puzzleNext":
		return decodeAnd(req.Params, nextPuzzle)
	case "puzzleDaily":
		return decodeAnd(req.Params, dailyPuzzle)
	case "puzzleByID":
		return decodeAnd(req.Params, puzzleByID)
	case "chesscomGames":
		return decodeAnd(req.Params, func(p struct {
			Username string
			Offset   int
		}) (any, error) {
			return s.chesscom.Recent(context.Background(), p.Username, p.Offset)
		})
	case "gameByLink":
		return decodeAnd(req.Params, func(p struct{ URL string }) (any, error) { return s.gameByLink(p.URL) })
	case "lichessGames":
		return decodeAnd(req.Params, func(p struct {
			Username string
			Offset   int
		}) (any, error) {
			return s.lichess.Recent(context.Background(), p.Username, p.Offset)
		})
	}
	return nil, fmt.Errorf("unknown method %q", req.Method)
}

func decodeAnd[P any](raw json.RawMessage, handle func(P) (any, error)) (any, error) {
	var p P
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &p); err != nil {
			return nil, fmt.Errorf("bad params: %w", err)
		}
	}
	return handle(p)
}

func (s *Server) hello() (any, error) {
	e, err := s.engine(&s.liveEng, liveThreads(), 256)
	if err != nil {
		return nil, err
	}
	return map[string]string{"engine": e.Name(), "version": Version}, nil
}

func (s *Server) startAnalysis(p analyseParams) (any, error) {
	pos, err := game.Inspect(p.FEN, "")
	if err != nil {
		return nil, err
	}
	s.live.stop()
	if pos.Status != game.Ongoing {
		return struct{}{}, nil
	}
	// MultiPV beyond the legal move count would never report its last rank.
	p.MultiPV = min(max(p.MultiPV, 1), len(pos.Legal))
	e, err := s.engine(&s.liveEng, liveThreads(), 256)
	if err != nil {
		return nil, err
	}
	s.live.start(func(ctx context.Context) { analyse(ctx, e, p, s.out) })
	return struct{}{}, nil
}

func (s *Server) startReview(p reviewParams) (any, error) {
	pool, err := s.reviewPool()
	if err != nil {
		return nil, err
	}
	s.nextReview++
	id := s.nextReview
	if s.reviewMemo == nil {
		s.reviewMemo = review.NewMemo()
	}
	memo := s.reviewMemo
	start := func() { s.reviews.add(id, func(ctx context.Context) { runReview(ctx, pool, memo, id, p, s.out) }) }
	return afterReply{result: map[string]int{"review": id}, start: start}, nil
}

// reviewPool starts the review's engines on first use: one Stockfish per
// worker, each searching its own run of positions on one thread.
func (s *Server) reviewPool() ([]review.Analyzer, error) {
	if len(s.reviewEngs) == 0 {
		s.reviewEngs = make([]*engine.Engine, reviewWorkers())
	}
	pool := make([]review.Analyzer, len(s.reviewEngs))
	for i := range s.reviewEngs {
		e, err := s.engine(&s.reviewEngs[i], 1, reviewHashMB)
		if err != nil {
			return nil, err
		}
		pool[i] = e
	}
	return pool, nil
}

// engine starts the process behind slot on first use.
func (s *Server) engine(slot **engine.Engine, threads, hashMB int) (*engine.Engine, error) {
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	if *slot != nil {
		return *slot, nil
	}
	if s.stockfish == "" {
		return nil, errors.New("stockfish not found (brew install stockfish)")
	}
	e, err := engine.Start(s.stockfish, threads, hashMB)
	if err != nil {
		return nil, err
	}
	*slot = e
	return e, nil
}

func (s *Server) close() {
	s.live.stop()
	s.reviews.stop()
	s.engineMu.Lock()
	defer s.engineMu.Unlock()
	for _, e := range append([]*engine.Engine{s.liveEng, s.botEng}, s.reviewEngs...) {
		if e != nil {
			e.Close()
		}
	}
}

// Half the cores for the board; the review gets one single-threaded engine
// per worker. Both stay responsive and the Mac keeps headroom for the UI.
func liveThreads() int { return max(1, runtime.NumCPU()/2) }

// Five engines: at depth 16 they review an 85-ply game in 15.5 s on a
// 10-core Mac against 40.5 s for one two-thread engine, and eight only get
// it to 13.6 s. Fewer on a Mac with fewer cores.
func reviewWorkers() int { return max(1, min(5, runtime.NumCPU()/2)) }

// reviewHashMB per review engine: each holds only its own run of positions.
const reviewHashMB = 64
