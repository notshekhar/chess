// Package bot plays the other side of a game at a chosen strength, and says
// how long it pretends to think so it can run out of time like a person.
//
// From 1400 up the strength is Stockfish's own UCI_Elo. Below that Stockfish
// can't go, so a weak bot asks for its top few moves at a shallow depth and
// picks among them by how much worse each is (a softmax over centipawns),
// with a chance of a plain random legal move: the cheaper the bot, the hotter
// the pick and the likelier the blunder.
package bot

import (
	"context"
	"errors"
	"math"
	"math/rand/v2"
	"time"

	"github.com/notshekhar/chess/internal/engine"
)

// Level is one bot: its name and rating, and how it chooses moves.
type Level struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Rating int    `json:"rating"`
	Blurb  string `json:"blurb"`

	limitElo    int     // Stockfish's UCI_Elo; 0 for a sampling bot or full strength
	depth       int     // search depth for a sampling bot
	candidates  int     // how many top moves a sampling bot weighs
	temperature float64 // centipawns: how readily it picks a worse move
	randomMove  float64 // chance of a uniformly random legal move
	moveTime    time.Duration
}

// Levels are the bots, weakest first. Ratings under 1400 are estimates.
var Levels = []Level{
	{ID: "pebble", Name: "Pebble", Rating: 250, Blurb: "Knows how the pieces move. Mostly.", depth: 1, candidates: 30, temperature: 400, randomMove: 0.3},
	{ID: "sprout", Name: "Sprout", Rating: 400, Blurb: "Grabs what it sees, hangs the rest.", depth: 2, candidates: 20, temperature: 250, randomMove: 0.15},
	{ID: "rookie", Name: "Rookie", Rating: 600, Blurb: "Spots one-move threats, sometimes.", depth: 3, candidates: 12, temperature: 170, randomMove: 0.08},
	{ID: "weekend", Name: "Weekend", Rating: 800, Blurb: "Plays for fun, blunders under pressure.", depth: 4, candidates: 10, temperature: 120, randomMove: 0.05},
	{ID: "club", Name: "Club", Rating: 1000, Blurb: "Develops, castles, misses tactics.", depth: 5, candidates: 8, temperature: 80, randomMove: 0.03},
	{ID: "tactician", Name: "Tactician", Rating: 1200, Blurb: "Finds forks, leaves its own pieces loose.", depth: 6, candidates: 6, temperature: 50, randomMove: 0.01},
	{ID: "strategist", Name: "Strategist", Rating: 1400, Blurb: "Solid, plans a little.", limitElo: 1400, moveTime: 300 * time.Millisecond},
	{ID: "expert", Name: "Expert", Rating: 1700, Blurb: "Punishes loose play.", limitElo: 1700, moveTime: 300 * time.Millisecond},
	{ID: "candidate", Name: "Candidate", Rating: 2000, Blurb: "Strong club player.", limitElo: 2000, moveTime: 400 * time.Millisecond},
	{ID: "master", Name: "Master", Rating: 2300, Blurb: "Master strength.", limitElo: 2300, moveTime: 400 * time.Millisecond},
	{ID: "grandmaster", Name: "Grandmaster", Rating: 2600, Blurb: "Grandmaster strength.", limitElo: 2600, moveTime: 500 * time.Millisecond},
	{ID: "stockfish", Name: "Stockfish", Rating: 3200, Blurb: "Full strength. Good luck.", moveTime: 800 * time.Millisecond},
}

// Find returns the level with that id.
func Find(id string) (Level, bool) {
	for _, l := range Levels {
		if l.ID == id {
			return l, true
		}
	}
	return Level{}, false
}

// Searcher is the part of a Stockfish process a bot needs.
type Searcher interface {
	Analyze(ctx context.Context, fen string, opts engine.Options, onLine func(engine.Line)) (*engine.Result, error)
}

// Move picks the bot's move in fen; legal is every legal move (UCI).
func Move(ctx context.Context, e Searcher, l Level, fen string, legal []string, rng *rand.Rand) (string, error) {
	if len(legal) == 0 {
		return "", errors.New("bot: no legal moves")
	}
	if l.depth == 0 {
		res, err := e.Analyze(ctx, fen, engine.Options{LimitElo: l.limitElo, MoveTime: l.moveTime}, nil)
		if err != nil {
			return "", err
		}
		return res.Best, nil
	}
	if rng.Float64() < l.randomMove {
		return legal[rng.IntN(len(legal))], nil
	}
	res, err := e.Analyze(ctx, fen, engine.Options{Depth: l.depth, MultiPV: min(l.candidates, len(legal))}, nil)
	if err != nil {
		return "", err
	}
	return sample(res.Lines, l.temperature, rng, res.Best), nil
}

// sample picks a line's first move with weight exp(-(best-score)/temperature).
func sample(lines []engine.Line, temperature float64, rng *rand.Rand, fallback string) string {
	if len(lines) == 0 {
		return fallback
	}
	scores := make([]float64, 0, len(lines))
	best := math.Inf(-1)
	for _, l := range lines {
		s := centipawns(l)
		scores = append(scores, s)
		best = math.Max(best, s)
	}
	weights := make([]float64, len(lines))
	total := 0.0
	for i, s := range scores {
		weights[i] = math.Exp((s - best) / temperature)
		total += weights[i]
	}
	pick := rng.Float64() * total
	for i, w := range weights {
		pick -= w
		if pick <= 0 && len(lines[i].PV) > 0 {
			return lines[i].PV[0]
		}
	}
	return fallback
}

// centipawns scores a line for the mover, a mate counting as a huge swing.
func centipawns(l engine.Line) float64 {
	switch {
	case l.Mate > 0:
		return engine.MateScore - float64(l.Mate)
	case l.Mate < 0:
		return -engine.MateScore - float64(l.Mate)
	}
	return float64(l.Score)
}

// Think times, as fractions of a move's typical share of the clock.
const (
	// A typical move spends 1/50 of the base time plus most of the increment:
	// enough over a long game that a bot can lose on time, like a person.
	shareOfBase      = 1.0 / 50
	shareOfIncrement = 0.8
	openingMoves     = 4    // the first few moves come quickly, as if from memory
	longThinkChance  = 0.08 // now and then it sinks into a long think
	minThink         = 400 * time.Millisecond
	untimedTypical   = 2 * time.Second
)

// ThinkTime is how long the bot takes over move number moveNumber (1-based,
// its own moves) with this clock. It ignores the time left on purpose: a bot
// that never looks at its clock can flag.
func ThinkTime(base, increment time.Duration, moveNumber int, rng *rand.Rand) time.Duration {
	typical := untimedTypical
	if base > 0 {
		typical = time.Duration(float64(base)*shareOfBase + float64(increment)*shareOfIncrement)
	}
	var factor float64
	switch {
	case moveNumber <= openingMoves:
		factor = 0.1 + rng.Float64()*0.3
	case rng.Float64() < longThinkChance:
		factor = 2 + rng.Float64()*1.5
	default:
		factor = 0.25 + rng.Float64()*1.5
	}
	return max(minThink, time.Duration(float64(typical)*factor))
}
