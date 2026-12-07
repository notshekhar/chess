package engines

import (
	"encoding/json"
	"os"
	"path/filepath"
)

// Status is an entry as the app shows it: whether it's ready to use, and
// what it needs if it isn't.
type Status struct {
	Entry
	Installed bool `json:"installed"`
	// Version is what the engine called itself when it was installed: for
	// the preview, the build's date and commit ("Stockfish dev-20261206-4b89b17c").
	Version string `json:"version,omitempty"`
	// Needs names a missing program ("node"), empty when nothing is missing.
	Needs string `json:"needs,omitempty"`
}

// meta is written beside a downloaded engine.
type meta struct {
	// Command runs the engine: paths relative to its folder, except Node,
	// which is looked up on the Mac each time.
	Command []string `json:"command"`
	Name    string   `json:"name"`  // what the engine called itself
	Build   string   `json:"build"` // the GitHub tag or npm version it came from
}

const metaFile = "engine.json"

// Store is where downloaded engines live.
type Store struct {
	Dir string
	// Stockfish is the installed Stockfish's path, "" when there is none.
	Stockfish string
}

// Home is the app's folder, ~/.chess unless CHESS_HOME says otherwise
// (the app's tests point it at a temp folder).
func Home() string {
	if h := os.Getenv("CHESS_HOME"); h != "" {
		return h
	}
	home, _ := os.UserHomeDir()
	return filepath.Join(home, ".chess")
}

// NewStore is the store under the app's home.
func NewStore(stockfish string) *Store {
	return &Store{Dir: filepath.Join(Home(), "engines"), Stockfish: stockfish}
}

func (s *Store) folder(id string) string { return filepath.Join(s.Dir, id) }

// Statuses is every entry with its state.
func (s *Store) Statuses() []Status {
	out := make([]Status, 0, len(List))
	for _, e := range List {
		out = append(out, s.Status(e))
	}
	return out
}

// Status is one entry with its state.
func (s *Store) Status(e Entry) Status {
	st := Status{Entry: e}
	if e.kind == installed {
		st.Installed = s.Stockfish != ""
		return st
	}
	if e.kind == lite && NodePath() == "" {
		st.Needs = "node"
	}
	if m, err := readMeta(s.folder(e.ID)); err == nil {
		st.Installed = st.Needs == ""
		st.Version = m.Name
	}
	return st
}

// Command is how to run the engine with id; ok is false when it isn't
// installed or can't run here, and the caller falls back to System.
func (s *Store) Command(id string) (argv []string, ok bool) {
	e, found := Find(id)
	if !found {
		return nil, false
	}
	if e.kind == installed {
		return []string{s.Stockfish}, s.Stockfish != ""
	}
	m, err := readMeta(s.folder(id))
	if err != nil {
		return nil, false
	}
	return command(e, s.folder(id), m.Command)
}

// command makes a stored command runnable from dir.
func command(e Entry, dir string, stored []string) ([]string, bool) {
	if len(stored) == 0 {
		return nil, false
	}
	argv := make([]string, len(stored))
	for i, part := range stored {
		argv[i] = filepath.Join(dir, part)
	}
	if e.kind == lite {
		// Node may have moved (or gone) since the engine was installed.
		if argv[0] = NodePath(); argv[0] == "" {
			return nil, false
		}
	}
	return argv, true
}

// Remove deletes a downloaded engine.
func (s *Store) Remove(id string) error {
	if e, ok := Find(id); !ok || e.kind == installed {
		return nil
	}
	return os.RemoveAll(s.folder(id))
}

func readMeta(dir string) (meta, error) {
	var m meta
	data, err := os.ReadFile(filepath.Join(dir, metaFile))
	if err != nil {
		return m, err
	}
	return m, json.Unmarshal(data, &m)
}

func writeMeta(dir string, m meta) error {
	data, err := json.MarshalIndent(m, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(dir, metaFile), data, 0o644)
}
