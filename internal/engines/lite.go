package engines

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
)

// liteFiles are the lite build's two files: the Node loader, and the
// engine compiled to WebAssembly, which the loader finds beside itself.
var liteFiles = []struct {
	name string
	size int64 // for progress: unpkg doesn't always say
}{
	{"stockfish-19-lite.js", 33_426},
	{"stockfish-19-lite.wasm", 1_697_617},
}

// fetchLite downloads the lite build into dir and checks it runs under Node.
func (in *Installer) fetchLite(ctx context.Context, e Entry, dir string, progress Progress) (meta, error) {
	c := &counter{progress: progress}
	for _, f := range liteFiles {
		c.total += f.size
	}
	for _, f := range liteFiles {
		if err := in.download(ctx, in.Lite+"/"+f.name, filepath.Join(dir, f.name), 0o644, c); err != nil {
			return meta{}, err
		}
	}
	stored := []string{"node", liteFiles[0].name}
	name, err := probe(e, dir, stored)
	if err != nil {
		return meta{}, err
	}
	return meta{Command: stored, Name: name, Build: LiteVersion}, nil
}

// nodePaths are where Homebrew and the Node installer put node. An app
// started from Finder gets a bare PATH without them.
var nodePaths = []string{"/opt/homebrew/bin/node", "/usr/local/bin/node"}

// NodePath is Node.js on this Mac, "" when there is none.
func NodePath() string {
	if p, err := exec.LookPath("node"); err == nil {
		return p
	}
	for _, p := range nodePaths {
		if info, err := os.Stat(p); err == nil && !info.IsDir() {
			return p
		}
	}
	return ""
}
