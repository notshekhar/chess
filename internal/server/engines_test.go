package server

import (
	"archive/tar"
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// fakeEngine searches every position to the same score, so a test can tell
// which engine searched.
func fakeEngine(t *testing.T, dir, name string, cp int) string {
	t.Helper()
	script := fmt.Sprintf("#!/bin/sh\nwhile read line; do case \"$line\" in\n"+
		"uci) echo 'id name %s'; echo uciok;;\n"+
		"isready) echo readyok;;\n"+
		"go*) echo 'info depth 1 multipv 1 score cp %d nodes 1 nps 1 time 1 pv e2e4'; echo 'bestmove e2e4';;\n"+
		"quit) exit 0;;\nesac; done\n", name, cp)
	path := filepath.Join(dir, "stockfish")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	return path
}

// session is a server on pipes, with a downloaded Stockfish 18 beside the installed one.
type session struct {
	t      *testing.T
	server *Server
	in     io.WriteCloser
	lines  chan line // read all along: a pipe nobody reads blocks the server
	next   int
}

func newSession(t *testing.T) *session {
	home := t.TempDir()
	system := fakeEngine(t, filepath.Join(home, "brew"), "Installed Fish", 11)
	dir := filepath.Join(home, "engines", "sf-18")
	fakeEngine(t, dir, "Stockfish 18", 18)
	os.WriteFile(filepath.Join(dir, "engine.json"), []byte(`{"command":["stockfish"],"name":"Stockfish 18","build":"sf_18"}`), 0o644)

	toServer, in := io.Pipe()
	out, fromServer := io.Pipe()
	s := New(system, fromServer)
	s.store.Dir = filepath.Join(home, "engines")
	go s.Serve(toServer)
	t.Cleanup(func() { in.Close() })
	lines := make(chan line, 1024)
	go func() {
		sc := bufio.NewScanner(out)
		for sc.Scan() {
			var l line
			json.Unmarshal(sc.Bytes(), &l)
			lines <- l
		}
	}()
	return &session{t: t, server: s, in: in, lines: lines}
}

type line struct {
	ID     int             `json:"id"`
	Event  string          `json:"event"`
	Error  string          `json:"error"`
	Result json.RawMessage `json:"result"`
	Data   json.RawMessage `json:"data"`
}

func (s *session) send(method string, params any) int {
	s.next++
	body, _ := json.Marshal(map[string]any{"id": s.next, "method": method, "params": params})
	fmt.Fprintf(s.in, "%s\n", body)
	return s.next
}

// until reads lines until match takes one.
func (s *session) until(match func(line) bool) line {
	s.t.Helper()
	deadline := time.After(10 * time.Second)
	for {
		select {
		case l := <-s.lines:
			if match(l) {
				return l
			}
		case <-deadline:
			s.t.Fatal("timed out")
		}
	}
}

// analysed is the engine and score of a finished live search.
func (s *session) analysed(engineID string) (string, int) {
	s.send("analyse", map[string]any{"fen": startFEN, "multipv": 1, "depth": 1, "engine": engineID})
	var a Analysis
	s.until(func(l line) bool {
		json.Unmarshal(l.Data, &a)
		return l.Event == "analysis" && a.Done
	})
	return a.Engine, a.Lines[0].CP
}

func TestEachSearchRunsTheEngineItAsksFor(t *testing.T) {
	s := newSession(t)
	if id, cp := s.analysed("sf-18"); id != "sf-18" || cp != 18 {
		t.Errorf("asked for Stockfish 18, searched on %s: %d", id, cp)
	}
	if id, cp := s.analysed(""); id != "stockfish" || cp != 11 {
		t.Errorf("asked for no engine, searched on %s: %d", id, cp)
	}
	if id, cp := s.analysed("sf-17"); id != "stockfish" || cp != 11 {
		t.Errorf("asked for an engine never downloaded, searched on %s: %d", id, cp)
	}
	id := s.send("review", map[string]any{"startFen": startFEN, "moves": []string{"e2e4"}, "depth": 10, "engine": "sf-18"})
	reply := s.until(func(l line) bool { return l.ID == id })
	var started struct{ Engine string }
	json.Unmarshal(reply.Result, &started)
	if started.Engine != "sf-18" {
		t.Errorf("the review runs on %q", started.Engine)
	}
	done := s.until(func(l line) bool { return l.Event == "reviewDone" || l.Event == "reviewError" })
	if done.Event != "reviewDone" {
		t.Errorf("the review on Stockfish 18 ended with %s", done.Data)
	}
}

// Removing an engine stops its search; the next one falls back to the installed Stockfish.
func TestARemovedEngineIsNoLongerUsed(t *testing.T) {
	s := newSession(t)
	s.analysed("sf-18")
	id := s.send("removeEngine", map[string]string{"id": "sf-18"})
	reply := s.until(func(l line) bool { return l.ID == id })
	var st struct{ Installed bool }
	json.Unmarshal(reply.Result, &st)
	if reply.Error != "" || st.Installed {
		t.Fatalf("remove: %s %s", reply.Error, reply.Result)
	}
	if id, cp := s.analysed("sf-18"); id != "stockfish" || cp != 11 {
		t.Errorf("after removing Stockfish 18, it searched on %s: %d", id, cp)
	}
}

// Updating an engine in use: the next search runs the new build.
func TestAnUpdatedEngineSearchesWithTheNewBuild(t *testing.T) {
	s := newSession(t)
	s.analysed("sf-18")
	newer := fakeEngine(t, t.TempDir(), "Stockfish 18 again", 81)
	host := releaseHost(t, "sf_18", "stockfish-macos-universal", newer)
	s.server.installer.GitHub, s.server.installer.Client = host.URL, host.Client()
	id := s.send("installEngine", map[string]string{"id": "sf-18"})
	if reply := s.until(func(l line) bool { return l.ID == id }); reply.Error != "" {
		t.Fatal(reply.Error)
	}
	if id, cp := s.analysed("sf-18"); id != "sf-18" || cp != 81 {
		t.Errorf("after the update it searched on %s: %d", id, cp)
	}
}

// releaseHost is GitHub with one release carrying one Mac build.
func releaseHost(t *testing.T, tag, build, binary string) *httptest.Server {
	body, err := os.ReadFile(binary)
	if err != nil {
		t.Fatal(err)
	}
	var archive bytes.Buffer
	tw := tar.NewWriter(&archive)
	tw.WriteHeader(&tar.Header{Name: "stockfish/" + build, Mode: 0o755, Size: int64(len(body)), Typeflag: tar.TypeReg})
	tw.Write(body)
	tw.Close()
	var host *httptest.Server
	host = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/releases" {
			fmt.Fprintf(w, `[{"tag_name":%q,"assets":[{"name":"%s.tar","browser_download_url":"%s/dl","size":%d}]}]`,
				tag, build, host.URL, archive.Len())
			return
		}
		w.Write(archive.Bytes())
	}))
	t.Cleanup(host.Close)
	return host
}

func TestEnginesListsWhatsInstalled(t *testing.T) {
	s := newSession(t)
	id := s.send("engines", nil)
	var list []struct {
		ID        string
		Installed bool
	}
	json.Unmarshal(s.until(func(l line) bool { return l.ID == id }).Result, &list)
	installed := map[string]bool{}
	for _, e := range list {
		installed[e.ID] = e.Installed
	}
	if !installed["stockfish"] || !installed["sf-18"] || installed["sf-19"] {
		t.Errorf("installed = %v", installed)
	}
}
