package server

import (
	"context"
	"fmt"
	"math/rand/v2"
	"time"

	"github.com/notshekhar/chess/internal/bot"
	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/engines"
	"github.com/notshekhar/chess/internal/game"
)

// botHashMB: a bot searches shallow, one move at a time.
const botHashMB = 64

type botMoveParams struct {
	FEN         string `json:"fen"`
	Level       string `json:"level"`
	BaseMS      int64  `json:"baseMs"`
	IncrementMS int64  `json:"incrementMs"`
	MoveNumber  int    `json:"moveNumber"` // the bot's own moves, 1-based
}

type botMoveResult struct {
	UCI     string `json:"uci"`
	ThinkMS int64  `json:"thinkMs"` // how long the app should let the bot's clock run
}

// botMove picks the bot's move on its own Stockfish process, one at a time,
// so a bot never waits behind the live analysis or the review.
func (s *Server) botMove(p botMoveParams) (any, error) {
	level, ok := bot.Find(p.Level)
	if !ok {
		return nil, fmt.Errorf("unknown bot %q", p.Level)
	}
	pos, err := game.Inspect(p.FEN, "")
	if err != nil {
		return nil, err
	}
	e, err := s.start(&s.botEng, engines.System, 1, botHashMB)
	if err != nil {
		return nil, err
	}
	s.botMu.Lock()
	defer s.botMu.Unlock()
	rng := rand.New(rand.NewPCG(uint64(time.Now().UnixNano()), 0))
	move, err := bot.Move(context.Background(), e, level, p.FEN, pos.Legal, rng)
	if err != nil {
		return nil, err
	}
	think := bot.ThinkTime(time.Duration(p.BaseMS)*time.Millisecond, time.Duration(p.IncrementMS)*time.Millisecond, p.MoveNumber, rng)
	return botMoveResult{UCI: move, ThinkMS: think.Milliseconds()}, nil
}

type botDrawParams struct {
	FEN string `json:"fen"`
}

type botDrawResult struct {
	Accepts bool `json:"accepts"`
	Score   int  `json:"score"` // centipawns, from the mover's point of view
}

// botDraw answers a draw offer on the bot's own Stockfish (bot.AcceptsDraw).
func (s *Server) botDraw(p botDrawParams) (any, error) {
	e, err := s.start(&s.botEng, engines.System, 1, botHashMB)
	if err != nil {
		return nil, err
	}
	s.botMu.Lock()
	defer s.botMu.Unlock()
	res, err := e.Analyze(context.Background(), p.FEN, engine.Options{Depth: bot.DrawDepth}, nil)
	if err != nil {
		return nil, err
	}
	if len(res.Lines) == 0 {
		return nil, fmt.Errorf("no evaluation for %q", p.FEN)
	}
	best := res.Lines[0]
	return botDrawResult{Accepts: bot.AcceptsDraw(best), Score: best.Score}, nil
}
