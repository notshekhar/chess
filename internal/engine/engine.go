// Package engine drives native Stockfish processes over UCI.
//
// One process serves one search at a time. That is not a limitation worked
// around here, it is the design: searches are handed an engine checked out of a
// pool, so two concurrent analyses can never end up talking to the same
// process. An earlier browser-side version of this project shared a single
// engine between the live analysis and the game review, and the resulting
// check-then-act race would silently orphan one caller's search forever.
package engine

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"
)

// MateScore is the centipawn stand-in for a forced mate. It matches the value
// the PGN reader uses for annotated mates so both sources are comparable.
const MateScore = 32000

// Options configure a single search.
type Options struct {
	MultiPV  int           // principal variations to report, default 1
	Depth    int           // stop at this depth, 0 for no depth limit
	MoveTime time.Duration // stop after this long, 0 for no time limit
	Nodes    int64         // stop after this many nodes, 0 for no node limit

	// LimitElo caps playing strength for the opponent. Zero means full
	// strength. Stockfish accepts roughly 1320 and up; weaker requests are
	// clamped by the engine itself.
	LimitElo int

	// NewGame sends ucinewgame first, clearing the transposition table. Use it
	// when the position is unrelated to the previous search; leave it off while
	// stepping through one game so the hash stays warm.
	NewGame bool
}

func (o Options) multipv() int {
	if o.MultiPV < 1 {
		return 1
	}
	return o.MultiPV
}

// Line is one principal variation at one depth.
type Line struct {
	Rank     int      `json:"rank"` // 1 is the best line
	Depth    int      `json:"depth"`
	SelDepth int      `json:"selDepth"`
	Score    int      `json:"score"` // centipawns, from the mover's point of view
	Mate     int      `json:"mate"`  // signed moves to mate, 0 when none
	Nodes    int64    `json:"nodes"`
	NPS      int64    `json:"nps"`
	TimeMS   int64    `json:"timeMs"`
	PV       []string `json:"pv"` // UCI moves
}

// IsMate reports whether the line ends in a forced mate.
func (l *Line) IsMate() bool { return l.Mate != 0 }

// Result is a finished search.
type Result struct {
	Best   string `json:"best"`
	Ponder string `json:"ponder,omitempty"`
	Lines  []Line `json:"lines"`
	Depth  int    `json:"depth"`
}

// Engine is one Stockfish process.
type Engine struct {
	cmd   *exec.Cmd
	stdin io.WriteCloser
	lines chan string
	errCh chan error

	mu      sync.Mutex
	options map[string]string
	closed  bool
	name    string
}

// Name is what the engine called itself during the handshake, e.g. "Stockfish 19".
func (e *Engine) Name() string { return e.name }

// Start launches an engine process. path is the Stockfish binary; threads and
// hashMB configure it once at startup.
func Start(path string, threads, hashMB int) (*Engine, error) {
	return StartCommand([]string{path}, threads, hashMB)
}

// StartCommand launches an engine run by a command with arguments, such as
// a WebAssembly build under Node: argv[0] is the program.
func StartCommand(argv []string, threads, hashMB int) (*Engine, error) {
	if len(argv) == 0 {
		return nil, errors.New("engine: no command")
	}
	path := argv[0]
	cmd := exec.Command(path, argv[1:]...)
	stdin, err := cmd.StdinPipe()
	if err != nil {
		return nil, err
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return nil, err
	}
	if err := cmd.Start(); err != nil {
		return nil, fmt.Errorf("engine: starting %s: %w", path, err)
	}

	e := &Engine{
		cmd:     cmd,
		stdin:   stdin,
		lines:   make(chan string, 256),
		errCh:   make(chan error, 1),
		options: map[string]string{},
	}

	go func() {
		defer close(e.lines)
		sc := bufio.NewScanner(stdout)
		sc.Buffer(make([]byte, 0, 64<<10), 1<<20)
		for sc.Scan() {
			e.lines <- sc.Text()
		}
		if err := sc.Err(); err != nil {
			select {
			case e.errCh <- err:
			default:
			}
		}
	}()

	if err := e.handshake(); err != nil {
		e.Close()
		return nil, err
	}
	if threads > 0 {
		e.setOption("Threads", strconv.Itoa(threads))
	}
	if hashMB > 0 {
		e.setOption("Hash", strconv.Itoa(hashMB))
	}
	if err := e.isready(5 * time.Second); err != nil {
		e.Close()
		return nil, err
	}
	return e, nil
}

func (e *Engine) send(cmd string) error {
	if e.closed {
		return errors.New("engine: process is closed")
	}
	_, err := io.WriteString(e.stdin, cmd+"\n")
	return err
}

// handshake performs the uci/uciok exchange and records the engine's name.
func (e *Engine) handshake() error {
	if err := e.send("uci"); err != nil {
		return err
	}
	deadline := time.After(10 * time.Second)
	for {
		select {
		case line, ok := <-e.lines:
			if !ok {
				return errors.New("engine: process exited during handshake")
			}
			if name, found := strings.CutPrefix(line, "id name "); found {
				e.name = name
			}
			if line == "uciok" {
				return nil
			}
		case <-deadline:
			return errors.New("engine: timed out waiting for uciok")
		}
	}
}

// isready blocks until the engine reports readyok.
//
// The readyok handler deliberately sits outside any other state check: an
// earlier version nested it under a "have we seen uciok yet" guard, which made
// the branch unreachable and hung startup.
func (e *Engine) isready(timeout time.Duration) error {
	if err := e.send("isready"); err != nil {
		return err
	}
	deadline := time.After(timeout)
	for {
		select {
		case line, ok := <-e.lines:
			if !ok {
				return errors.New("engine: process exited waiting for readyok")
			}
			if line == "readyok" {
				return nil
			}
		case <-deadline:
			return errors.New("engine: timed out waiting for readyok")
		}
	}
}

// setOption records and sends a UCI option, skipping the write when the engine
// already holds that value.
func (e *Engine) setOption(name, value string) error {
	if e.options[name] == value {
		return nil
	}
	e.options[name] = value
	return e.send(fmt.Sprintf("setoption name %s value %s", name, value))
}

// closeGrace is how long Close waits for Stockfish to quit before killing it.
const closeGrace = 2 * time.Second

// Close stops the engine process.
func (e *Engine) Close() error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.closed {
		return nil
	}
	// Quit before marking it closed: send refuses a closed engine. Closing
	// stdin too means it sees the end even if the line is lost.
	e.send("quit")
	e.closed = true
	e.stdin.Close()
	done := make(chan struct{})
	go func() { e.cmd.Wait(); close(done) }()
	select {
	case <-done:
	case <-time.After(closeGrace):
		e.cmd.Process.Kill()
		<-done
	}
	return nil
}

// Analyze searches a position and returns the finished result. onLine, if
// given, is called for every info line as the search deepens, which is what
// feeds the live evaluation display.
//
// Cancelling ctx stops the search cleanly and returns whatever had been found,
// rather than abandoning the process mid-search: an engine left running would
// keep writing info lines into the next caller's result.
func (e *Engine) Analyze(ctx context.Context, fen string, opts Options, onLine func(Line)) (*Result, error) {
	e.mu.Lock()
	defer e.mu.Unlock()

	if err := e.prepare(fen, opts); err != nil {
		return nil, err
	}
	if err := e.send(buildGo(opts)); err != nil {
		return nil, err
	}

	res := &Result{}
	best := map[int]Line{}
	stopped := false

	for {
		select {
		case <-ctx.Done():
			if !stopped {
				stopped = true
				e.send("stop")
				// Do not return here. The engine still owes a bestmove, and
				// leaving it unread would corrupt the next search's output.
			}
		case err := <-e.errCh:
			return nil, err

		case line, ok := <-e.lines:
			if !ok {
				return nil, errors.New("engine: process exited during search")
			}
			switch {
			case strings.HasPrefix(line, "info "):
				l, ok := parseInfo(line)
				if !ok {
					continue
				}
				best[l.Rank] = l
				if l.Depth > res.Depth {
					res.Depth = l.Depth
				}
				if onLine != nil {
					onLine(l)
				}

			case strings.HasPrefix(line, "bestmove"):
				f := strings.Fields(line)
				if len(f) >= 2 {
					res.Best = f[1]
				}
				if len(f) >= 4 && f[2] == "ponder" {
					res.Ponder = f[3]
				}
				for rank := 1; rank <= opts.multipv(); rank++ {
					if l, ok := best[rank]; ok {
						res.Lines = append(res.Lines, l)
					}
				}
				if ctx.Err() != nil {
					return res, ctx.Err()
				}
				return res, nil
			}
		}
	}
}

// prepare applies per-search options and sets the position.
func (e *Engine) prepare(fen string, opts Options) error {
	if opts.NewGame {
		if err := e.send("ucinewgame"); err != nil {
			return err
		}
	}
	if err := e.setOption("MultiPV", strconv.Itoa(opts.multipv())); err != nil {
		return err
	}
	if opts.LimitElo > 0 {
		if err := e.setOption("UCI_LimitStrength", "true"); err != nil {
			return err
		}
		if err := e.setOption("UCI_Elo", strconv.Itoa(opts.LimitElo)); err != nil {
			return err
		}
	} else if err := e.setOption("UCI_LimitStrength", "false"); err != nil {
		return err
	}
	if err := e.isready(5 * time.Second); err != nil {
		return err
	}
	return e.send("position fen " + fen)
}

func buildGo(opts Options) string {
	var b strings.Builder
	b.WriteString("go")
	if opts.Depth > 0 {
		fmt.Fprintf(&b, " depth %d", opts.Depth)
	}
	if opts.MoveTime > 0 {
		fmt.Fprintf(&b, " movetime %d", opts.MoveTime.Milliseconds())
	}
	if opts.Nodes > 0 {
		fmt.Fprintf(&b, " nodes %d", opts.Nodes)
	}
	if opts.Depth == 0 && opts.MoveTime == 0 && opts.Nodes == 0 {
		b.WriteString(" infinite")
	}
	return b.String()
}

// parseInfo reads a UCI info line. Lines without a score, and the bound-only
// lines Stockfish emits mid-window, carry no usable evaluation and are dropped.
func parseInfo(line string) (Line, bool) {
	f := strings.Fields(line)
	var l Line
	l.Rank = 1
	hasScore := false

	for i := 1; i < len(f); i++ {
		switch f[i] {
		case "depth":
			l.Depth, _ = atoiAt(f, i+1)
			i++
		case "seldepth":
			l.SelDepth, _ = atoiAt(f, i+1)
			i++
		case "multipv":
			l.Rank, _ = atoiAt(f, i+1)
			i++
		case "nodes":
			n, _ := atoiAt(f, i+1)
			l.Nodes = int64(n)
			i++
		case "nps":
			n, _ := atoiAt(f, i+1)
			l.NPS = int64(n)
			i++
		case "time":
			n, _ := atoiAt(f, i+1)
			l.TimeMS = int64(n)
			i++
		case "score":
			if i+2 >= len(f) {
				return l, false
			}
			v, ok := atoiAt(f, i+2)
			if !ok {
				return l, false
			}
			switch f[i+1] {
			case "cp":
				l.Score = v
			case "mate":
				l.Mate = v
				if v >= 0 {
					l.Score = MateScore - v
				} else {
					l.Score = -MateScore - v
				}
			default:
				return l, false
			}
			hasScore = true
			i += 2
		case "lowerbound", "upperbound":
			// A fail-high or fail-low is not a real evaluation yet.
			return l, false
		case "pv":
			l.PV = append(l.PV, f[i+1:]...)
			i = len(f)
		}
	}
	return l, hasScore && l.Depth > 0
}

func atoiAt(f []string, i int) (int, bool) {
	if i >= len(f) {
		return 0, false
	}
	v, err := strconv.Atoi(f[i])
	if err != nil {
		return 0, false
	}
	return v, true
}
