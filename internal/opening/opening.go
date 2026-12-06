// Package opening names chess openings and knows which positions are book:
// theory, from Lichess's chess-openings data set (CC0, embedded from data/).
// Positions are matched by the board, side to move and castling rights, so a
// line reached by another move order is still book.
package opening

import (
	"bufio"
	"embed"
	"io/fs"
	"strings"
	"sync"
	"unicode"

	"github.com/notshekhar/chess/internal/chess"
)

//go:embed data/*.tsv
var files embed.FS

// Opening is a named line: its ECO code and name.
type Opening struct {
	ECO  string `json:"eco"`
	Name string `json:"name"`
}

var book = sync.OnceValue(load)

// Lookup names the position if it's in the book; positions inside a named
// line but not named themselves carry the shortest line through them.
func Lookup(pos chess.Position) (Opening, bool) {
	o, ok := book()[key(pos.FEN())]
	return o, ok
}

// key is the FEN's board, side to move and castling: the move counters and
// the en-passant square don't change which opening it is.
func key(fen string) string {
	fields := strings.Fields(fen)
	if len(fields) < 3 {
		return fen
	}
	return strings.Join(fields[:3], " ")
}

func load() map[string]Opening {
	out := map[string]Opening{}
	named := map[string]bool{}
	names, _ := fs.Glob(files, "data/*.tsv")
	for _, name := range names {
		f, err := files.Open(name)
		if err != nil {
			continue
		}
		sc := bufio.NewScanner(f)
		sc.Scan() // header
		for sc.Scan() {
			cols := strings.Split(sc.Text(), "\t")
			if len(cols) == 3 {
				addLine(out, named, Opening{ECO: cols[0], Name: cols[1]}, cols[2])
			}
		}
		f.Close()
	}
	return out
}

// addLine plays a line's moves: its last position takes the line's name, and
// the ones on the way are book too, under this name until one has its own.
func addLine(out map[string]Opening, named map[string]bool, o Opening, pgn string) {
	pos := chess.Start()
	moves := sanMoves(pgn)
	for i, san := range moves {
		m, err := pos.ParseSAN(san)
		if err != nil {
			return
		}
		pos = pos.MakeMove(m)
		k := key(pos.FEN())
		if i == len(moves)-1 {
			out[k], named[k] = o, true
		} else if _, seen := out[k]; !seen {
			out[k] = o
		}
	}
}

// sanMoves drops move numbers ("1." "12...") from a PGN move list.
func sanMoves(pgn string) []string {
	var moves []string
	for _, tok := range strings.Fields(pgn) {
		if tok != "" && !unicode.IsDigit(rune(tok[0])) {
			moves = append(moves, tok)
		}
	}
	return moves
}
