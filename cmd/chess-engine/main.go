// chess-engine is the Chess app's chess backend: rules, PGN loading, live
// Stockfish analysis and game review over a JSON-lines protocol on
// stdin/stdout. The app starts it as a child; it exits when stdin closes.
package main

import (
	"flag"
	"fmt"
	"os"

	"github.com/notshekhar/chess/internal/engine"
	"github.com/notshekhar/chess/internal/server"
)

func main() {
	path := flag.String("stockfish", "", "path to the stockfish binary (default: PATH, then Homebrew)")
	version := flag.Bool("version", false, "print the version and exit")
	flag.Parse()
	if *version {
		fmt.Println(server.Version)
		return
	}
	found, err := engine.Find(*path)
	if err != nil {
		// Still serve: rules and PGN loading work without an engine, and
		// hello reports the problem to the app.
		fmt.Fprintln(os.Stderr, err)
	}
	if err := server.New(found, os.Stdout).Serve(os.Stdin); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
