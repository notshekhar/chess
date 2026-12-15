package server

import (
	"bufio"
	"cmp"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"runtime"
	"sync"

	"github.com/notshekhar/chess/internal/bot"
	"github.com/notshekhar/chess/internal/chesscom"
	"github.com/notshekhar/chess/internal/engines"
	"github.com/notshekhar/chess/internal/game"
	"github.com/notshekhar/chess/internal/lichess"
	"github.com/notshekhar/chess/internal/review"
)

// Version is reported to the app in hello.
const Version = "0.1.0"

// maxLine bounds one request; a long PGN with clocks is a few hundred KB.
const maxLine = 16 << 20

// Server owns the engine processes: one for the live analysis of the
// board, a pool for the game review, so a review never stalls the eval bar,
// and one for a bot opponent. The live search and the review each run the
// engine the app picked for them (the installed Stockfish unless it picked
// a downloaded one); the bot always plays the installed Stockfish.
type Server struct {
	store     *engines.Store
	installer *engines.Installer
	downloads downloads
	out       *writer
	chesscom  *chesscom.Client
	lichess   *lichess.Client

	engineMu   sync.Mutex
	liveEng    slot
	reviewEngs []slot
	botEng     slot
	botMu      sync.Mutex

	live       job
	reviews    reviewQueue
	memos      map[string]*review.Memo // each engine's searches every review shares, so a re-review only searches what's new
	nextReview int
}

// New makes a server whose installed Stockfish is the binary at path, with
// downloaded engines in the app's home.
func New(path string, w io.Writer) *Server {
	store := engines.NewStore(path)
	return &Server{store: store, installer: engines.NewInstaller(store), out: newWriter(w),
		chesscom: chesscom.New(), lichess: lichess.New(), memos: map[string]*review.Memo{}}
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
var slow = map[string]bool{"chesscomGames": true, "gameByLink": true, "lichessGames": true, "botMove": true, "botDraw": true, "installEngine": true}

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
	case "engines":
		return s.store.Statuses(), nil
	case "installEngine":
		return decodeAnd(req.Params, s.installEngine)
	case "cancelInstall":
		return decodeAnd(req.Params, func(p engineParams) (any, error) { s.downloads.cancel(p.ID); return struct{}{}, nil })
	case "removeEngine":
		return decodeAnd(req.Params, s.removeEngine)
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

// hello starts the live engine (the installed Stockfish, or the one already searching).
func (s *Server) hello() (any, error) {
	s.engineMu.Lock()
	id := cmp.Or(s.liveEng.id, engines.System)
	s.engineMu.Unlock()
	e, err := s.start(&s.liveEng, id, liveThreads, liveHashMB)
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
	if p.Engine, err = s.resolve(p.Engine); err != nil {
		return nil, err
	}
	e, err := s.start(&s.liveEng, p.Engine, liveThreads, liveHashMB)
	if err != nil {
		return nil, err
	}
	s.live.start(func(ctx context.Context) { analyse(ctx, e, p, s.out) })
	return struct{}{}, nil
}

func (s *Server) startReview(p reviewParams) (any, error) {
	id, err := s.resolve(p.Engine)
	if err != nil {
		return nil, err
	}
	s.nextReview++
	n := s.nextReview
	run := func(ctx context.Context) {
		pool, err := s.reviewPool(id)
		if err != nil {
			s.out.emit("reviewError", map[string]any{"review": n, "error": err.Error()})
			return
		}
		runReview(ctx, pool, s.memo(id), n, p, s.out)
	}
	start := func() { s.reviews.add(n, run) }
	return afterReply{result: map[string]any{"review": n, "engine": id}, start: start}, nil
}

func (s *Server) close() {
	s.downloads.stop()
	s.live.stop()
	s.reviews.stop()
	s.closeEngines()
}

// liveThreads for the board's engine. Its searches stop at a depth, and
// Stockfish's extra threads mostly search the same tree again: measured on a
// 10-core Mac (MultiPV 3), five threads took 4.3x the CPU of one at depth 18
// to answer only 10% sooner, and 4.6x at depth 22 while finishing slower. Two
// is the one count that pays: 1.3x the CPU for 34% sooner at depth 22.
const liveThreads = 2

// Five engines: at depth 16 they review an 85-ply game in 15.5 s on a
// 10-core Mac against 40.5 s for one two-thread engine, and eight only get
// it to 13.6 s. Fewer on a Mac with fewer cores.
func reviewWorkers() int { return max(1, min(5, runtime.NumCPU()/2)) }

// reviewHashMB per review engine: each holds only its own run of positions.
const reviewHashMB = 64

// liveHashMB for the board's engine, which searches one position deep.
const liveHashMB = 256
