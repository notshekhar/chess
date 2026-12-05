package engine

import (
	"errors"
	"os"
	"os/exec"
)

// knownPaths are where Homebrew and manual installs put Stockfish. An app
// started from Finder gets a bare PATH without Homebrew on it, so PATH alone
// is not enough.
var knownPaths = []string{
	"/opt/homebrew/bin/stockfish",
	"/usr/local/bin/stockfish",
	"/usr/bin/stockfish",
}

// Find locates a Stockfish binary: an explicit path first, then PATH, then
// the usual install locations.
func Find(path string) (string, error) {
	if path != "" {
		return exec.LookPath(path)
	}
	if p, err := exec.LookPath("stockfish"); err == nil {
		return p, nil
	}
	for _, p := range knownPaths {
		if info, err := os.Stat(p); err == nil && !info.IsDir() {
			return p, nil
		}
	}
	return "", errors.New("engine: stockfish not found (brew install stockfish)")
}
