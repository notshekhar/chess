// Command puzzles picks the puzzles the app ships from the Lichess puzzle
// database (CC0, https://database.lichess.org/#puzzles):
//
//	zstd -dc lichess_db_puzzle.csv.zst | go run ./scripts/puzzles > internal/puzzle/puzzles.tsv
//
// It keeps well-tested, well-liked puzzles, up to the same number in every 100
// points of rating from 400 to 2999, and inside each band takes the themes
// in turn so forks, pins, mates and endgames all show up at every level.
package main

import (
	"bufio"
	"encoding/csv"
	"fmt"
	"io"
	"os"
	"sort"
	"strconv"
	"strings"
)

const (
	lowestBand  = 4  // 400
	highestBand = 29 // 2900–2999
	perBand     = 240
	// Candidates kept per band before picking: plenty for every theme to get its turn.
	candidatesPerBand = 4000
)

// bar is a quality bar: a settled rating, enough plays, and players liked it.
type bar struct{ maxDeviation, minPlays, minPopularity int }

// tiers are tried in order: the strict bar fills most bands, and the looser
// one tops up the very easy and very hard bands, where few puzzles clear it.
var tiers = []bar{{80, 1000, 88}, {95, 200, 70}}

// motifs are the themes taken in turn, rarest first, so a common one
// (mateIn1, fork) can't crowd the rarer ones out of a band.
var motifs = []string{
	"smotheredMate", "doubleCheck", "interference", "xRayAttack", "zugzwang", "clearance",
	"capturingDefender", "intermezzo", "trappedPiece", "attraction", "skewer", "backRankMate",
	"deflection", "discoveredAttack", "promotion", "pin", "mateIn3", "quietMove", "defensiveMove",
	"rookEndgame", "pawnEndgame", "sacrifice", "hangingPiece", "mateIn2", "fork", "mateIn1",
	"endgame", "advantage", "crushing",
}

type puzzle struct {
	id, fen, moves string
	rating         int
	themes         string
}

func main() {
	bands, err := readCandidates(os.Stdin)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()
	for band := lowestBand; band <= highestBand; band++ {
		var picked []puzzle
		for tier := range tiers {
			picked = append(picked, pickByTheme(bands[key{band, tier}], perBand-len(picked))...)
		}
		sort.Slice(picked, func(i, j int) bool { return picked[i].rating < picked[j].rating })
		for _, p := range picked {
			fmt.Fprintf(out, "%s\t%s\t%s\t%d\t%s\n", p.id, p.fen, p.moves, p.rating, p.themes)
		}
	}
}

// key files a candidate by rating band and the first quality tier it clears.
type key struct{ band, tier int }

// readCandidates keeps the puzzles that clear a quality bar, by band and tier.
func readCandidates(r io.Reader) (map[key][]puzzle, error) {
	rows := csv.NewReader(bufio.NewReaderSize(r, 1<<20))
	rows.ReuseRecord = true
	if _, err := rows.Read(); err != nil { // header
		return nil, err
	}
	bands := map[key][]puzzle{}
	for {
		rec, err := rows.Read()
		if err == io.EOF {
			return bands, nil
		}
		if err != nil {
			return nil, err
		}
		p, tier := keep(rec)
		k := key{p.rating / 100, tier}
		if tier < 0 || k.band < lowestBand || k.band > highestBand || len(bands[k]) >= candidatesPerBand {
			continue
		}
		bands[k] = append(bands[k], p)
	}
}

// keep reads one row (PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,…)
// and says which tier's bar it clears first, or -1 for none.
func keep(rec []string) (puzzle, int) {
	rating, _ := strconv.Atoi(rec[3])
	deviation, _ := strconv.Atoi(rec[4])
	popularity, _ := strconv.Atoi(rec[5])
	plays, _ := strconv.Atoi(rec[6])
	p := puzzle{id: rec[0], fen: rec[1], moves: rec[2], rating: rating, themes: rec[7]}
	for i, b := range tiers {
		if deviation <= b.maxDeviation && popularity >= b.minPopularity && plays >= b.minPlays {
			return p, i
		}
	}
	return p, -1
}

// pickByTheme takes up to n puzzles, one per motif in turn, each puzzle
// filed under its rarest motif.
func pickByTheme(candidates []puzzle, n int) []puzzle {
	queues := map[string][]puzzle{}
	for _, p := range candidates {
		queues[primaryMotif(p.themes)] = append(queues[primaryMotif(p.themes)], p)
	}
	order := append(append([]string{}, motifs...), "")
	var picked []puzzle
	for len(picked) < n {
		took := false
		for _, m := range order {
			if len(queues[m]) > 0 && len(picked) < n {
				picked = append(picked, queues[m][0])
				queues[m] = queues[m][1:]
				took = true
			}
		}
		if !took {
			break
		}
	}
	return picked
}

func primaryMotif(themes string) string {
	have := strings.Fields(themes)
	for _, m := range motifs {
		for _, t := range have {
			if t == m {
				return m
			}
		}
	}
	return ""
}
