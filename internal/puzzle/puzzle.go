// Package puzzle holds the tactics puzzles the app ships, picked from the
// Lichess puzzle database by scripts/puzzles, and chooses which one to show
// next.
//
// A puzzle starts one move early, as on Lichess: FEN is the position before
// the opponent's move, Moves[0] is that move, and the solver plays every
// other move after it.
package puzzle

import (
	_ "embed"
	"fmt"
	"hash/fnv"
	"sort"
	"strconv"
	"strings"
	"sync"
)

//go:embed puzzles.tsv
var shipped string

// Puzzle is one position to solve.
type Puzzle struct {
	ID     string   `json:"id"`
	FEN    string   `json:"fen"`
	Moves  []string `json:"moves"`
	Rating int      `json:"rating"`
	Themes []string `json:"themes"`
}

// Set is every puzzle, easiest first.
type Set struct {
	puzzles []Puzzle
}

// Shipped is the set built into the binary, read once.
var Shipped = sync.OnceValues(func() (*Set, error) { return Parse(shipped) })

// Parse reads scripts/puzzles' output: one puzzle per line, tab-separated
// id, FEN, moves, rating and themes (both lists space-separated).
func Parse(text string) (*Set, error) {
	var out []Puzzle
	for n, line := range strings.Split(strings.TrimSpace(text), "\n") {
		f := strings.Split(line, "\t")
		if len(f) != 5 {
			return nil, fmt.Errorf("puzzle line %d: want 5 fields, got %d", n+1, len(f))
		}
		rating, err := strconv.Atoi(f[3])
		if err != nil {
			return nil, fmt.Errorf("puzzle line %d: rating: %w", n+1, err)
		}
		out = append(out, Puzzle{ID: f[0], FEN: f[1], Moves: strings.Fields(f[2]), Rating: rating, Themes: strings.Fields(f[4])})
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].Rating < out[j].Rating })
	return &Set{puzzles: out}, nil
}

// Len is how many puzzles the set has.
func (s *Set) Len() int { return len(s.puzzles) }

// All returns every puzzle, easiest first.
func (s *Set) All() []Puzzle { return s.puzzles }

// Query asks for a puzzle near a rating, optionally of one theme, that the
// player hasn't seen.
type Query struct {
	Rating int      `json:"rating"`
	Theme  string   `json:"theme"`
	Seen   []string `json:"seen"`
}

// windows are how far from the player's rating to look, nearest first: a
// theme with few puzzles at that level still finds one further out.
var windows = []int{75, 150, 300, 600, 4000}

// Next picks a puzzle for q; pick(n) chooses one of n candidates (random in
// the app, fixed in tests). Seen puzzles come back only once every match is seen.
func (s *Set) Next(q Query, pick func(n int) int) (Puzzle, error) {
	seen := make(map[string]bool, len(q.Seen))
	for _, id := range q.Seen {
		seen[id] = true
	}
	for _, skipSeen := range []bool{true, false} {
		for _, w := range windows {
			if c := s.candidates(q, w, seen, skipSeen); len(c) > 0 {
				return c[pick(len(c))], nil
			}
		}
	}
	return Puzzle{}, fmt.Errorf("no puzzles with the theme %q", q.Theme)
}

func (s *Set) candidates(q Query, window int, seen map[string]bool, skipSeen bool) []Puzzle {
	lo := sort.Search(len(s.puzzles), func(i int) bool { return s.puzzles[i].Rating >= q.Rating-window })
	var out []Puzzle
	for _, p := range s.puzzles[lo:] {
		if p.Rating > q.Rating+window {
			break
		}
		if (skipSeen && seen[p.ID]) || (q.Theme != "" && !p.Has(q.Theme)) {
			continue
		}
		out = append(out, p)
	}
	return out
}

// ByID finds one puzzle, for trying again a puzzle already played.
func (s *Set) ByID(id string) (Puzzle, error) {
	for _, p := range s.puzzles {
		if p.ID == id {
			return p, nil
		}
	}
	return Puzzle{}, fmt.Errorf("no puzzle %q", id)
}

// Has reports whether the puzzle carries theme.
func (p Puzzle) Has(theme string) bool {
	for _, t := range p.Themes {
		if t == theme {
			return true
		}
	}
	return false
}

// Daily ratings: the day's puzzle is one most club players can solve with thought.
const dailyLow, dailyHigh = 1300, 1900

// Daily is the same puzzle for everyone on a given day ("2026-12-05").
func (s *Set) Daily(day string) Puzzle {
	lo := sort.Search(len(s.puzzles), func(i int) bool { return s.puzzles[i].Rating >= dailyLow })
	hi := sort.Search(len(s.puzzles), func(i int) bool { return s.puzzles[i].Rating > dailyHigh })
	h := fnv.New32a()
	h.Write([]byte(day))
	return s.puzzles[lo+int(h.Sum32()%uint32(hi-lo))]
}
