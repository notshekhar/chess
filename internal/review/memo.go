package review

import (
	"strconv"
	"sync"
)

// memoLimit bounds the memo: about 400 long games of positions, a few MB.
// When it fills, it starts over rather than tracking what's oldest.
const memoLimit = 30000

// Memo remembers finished searches by position and depth, so reviewing a
// game again (a live game that grew a move, or a review that stepped aside
// for another) only searches what's new. Safe for concurrent use; a nil
// Memo remembers nothing.
type Memo struct {
	mu    sync.Mutex
	found map[string]searched
}

func NewMemo() *Memo { return &Memo{found: map[string]searched{}} }

func memoKey(fen string, depth int) string { return fen + "|" + strconv.Itoa(depth) }

func (m *Memo) get(fen string, depth int) (searched, bool) {
	if m == nil {
		return searched{}, false
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	s, ok := m.found[memoKey(fen, depth)]
	return s, ok
}

func (m *Memo) put(fen string, depth int, s searched) {
	if m == nil {
		return
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if len(m.found) >= memoLimit {
		clear(m.found)
	}
	m.found[memoKey(fen, depth)] = s
}
