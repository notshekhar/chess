package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os/exec"
	"path/filepath"
	"testing"
	"time"

	"github.com/notshekhar/chess/internal/engine"
)

// proc is a running chess-engine with helpers to talk to it.
type proc struct {
	t     *testing.T
	cmd   *exec.Cmd
	in    io.WriteCloser
	lines chan map[string]any
	id    int
}

func startProc(t *testing.T) *proc {
	t.Helper()
	if _, err := engine.Find(""); err != nil {
		t.Skip("stockfish not installed:", err)
	}
	bin := filepath.Join(t.TempDir(), "chess-engine")
	if out, err := exec.Command("go", "build", "-o", bin, ".").CombinedOutput(); err != nil {
		t.Fatalf("build: %v\n%s", err, out)
	}
	cmd := exec.Command(bin)
	in, _ := cmd.StdinPipe()
	out, _ := cmd.StdoutPipe()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	p := &proc{t: t, cmd: cmd, in: in, lines: make(chan map[string]any, 1024)}
	go func() {
		sc := bufio.NewScanner(out)
		sc.Buffer(nil, 16<<20)
		for sc.Scan() {
			var m map[string]any
			json.Unmarshal(sc.Bytes(), &m)
			p.lines <- m
		}
		close(p.lines)
	}()
	t.Cleanup(func() { in.Close(); cmd.Process.Kill(); cmd.Wait() })
	return p
}

func (p *proc) send(method string, params any) int {
	p.id++
	b, _ := json.Marshal(map[string]any{"id": p.id, "method": method, "params": params})
	fmt.Fprintf(p.in, "%s\n", b)
	return p.id
}

// await reads lines until match returns true, failing after timeout.
func (p *proc) await(timeout time.Duration, match func(map[string]any) bool) map[string]any {
	p.t.Helper()
	deadline := time.After(timeout)
	for {
		select {
		case m, ok := <-p.lines:
			if !ok {
				p.t.Fatal("engine closed its output")
			}
			if match(m) {
				return m
			}
		case <-deadline:
			p.t.Fatal("timed out")
		}
	}
}

func (p *proc) call(method string, params any) map[string]any {
	p.t.Helper()
	id := p.send(method, params)
	m := p.await(30*time.Second, func(m map[string]any) bool { return m["id"] == float64(id) })
	if e, ok := m["error"]; ok {
		p.t.Fatalf("%s: %v", method, e)
	}
	res, _ := m["result"].(map[string]any)
	return res
}

func isEvent(name string) func(map[string]any) bool {
	return func(m map[string]any) bool { return m["event"] == name }
}

func TestHelloLoadAnalyseReview(t *testing.T) {
	p := startProc(t)
	if hello := p.call("hello", nil); hello["engine"] == "" {
		t.Errorf("hello = %v", hello)
	}

	g := p.call("load", map[string]string{"text": "1. e4 e5 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7# 1-0"})
	plies := g["plies"].([]any)
	if len(plies) != 7 || g["result"] != "1-0" {
		t.Fatalf("load = %v", g)
	}

	p.call("analyse", map[string]any{"fen": "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "multipv": 2, "depth": 12})
	done := p.await(30*time.Second, func(m map[string]any) bool {
		return m["event"] == "analysis" && m["data"].(map[string]any)["done"] == true
	})
	top := done["data"].(map[string]any)["lines"].([]any)[0].(map[string]any)
	if top["mate"] != float64(1) || top["san"].([]any)[0] != "Ra8#" {
		t.Errorf("top line = %v", top)
	}

	var moves []string
	for _, ply := range plies {
		moves = append(moves, ply.(map[string]any)["uci"].(string))
	}
	p.call("review", map[string]any{"startFen": g["startFen"], "moves": moves})
	sum := p.await(60*time.Second, isEvent("reviewDone"))
	counts := sum["data"].(map[string]any)["counts"].(map[string]any)["b"].(map[string]any)
	if counts["blunder"] != float64(1) {
		t.Errorf("black's tally = %v", counts)
	}
}

func TestErrorsAreAnswered(t *testing.T) {
	p := startProc(t)
	id := p.send("play", map[string]string{"fen": "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "uci": "e2e5"})
	m := p.await(10*time.Second, func(m map[string]any) bool { return m["id"] == float64(id) })
	if m["error"] == nil {
		t.Errorf("illegal move answered %v", m)
	}
}

// Closing stdin is how the app says goodbye; the process (and its Stockfish
// children) must exit instead of lingering.
func TestExitsWhenStdinCloses(t *testing.T) {
	p := startProc(t)
	p.call("hello", nil)
	p.in.Close()
	exited := make(chan error, 1)
	go func() { exited <- p.cmd.Wait() }()
	select {
	case <-exited:
	case <-time.After(5 * time.Second):
		t.Fatal("chess-engine still running 5s after stdin closed")
	}
}
