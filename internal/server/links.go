package server

import (
	"context"

	"github.com/notshekhar/chess/internal/chesscom"
	"github.com/notshekhar/chess/internal/lichess"
	"github.com/notshekhar/chess/internal/online"
)

// gameByLink opens any game link the app is given: a Lichess game, broadcast
// or study chapter, a chess.com event game, or a finished chess.com game.
// Games still being played come back Live, and the app asks again to follow them.
func (s *Server) gameByLink(link string) (any, error) {
	ctx := context.Background()
	switch {
	case lichess.IsLink(link):
		return s.lichess.GameByLink(ctx, link)
	case chesscom.IsEventLink(link):
		return s.chesscom.EventGame(ctx, link)
	}
	g, err := s.chesscom.GameByLink(ctx, link)
	if err != nil {
		return nil, err
	}
	return &online.Fetched{PGN: g.PGN, White: g.White.Username, Black: g.Black.Username}, nil
}
