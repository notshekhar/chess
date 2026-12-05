// Package server is chess-engine's stdio protocol: one JSON object per line.
//
//	request   {"id": 1, "method": "load", "params": {...}}
//	response  {"id": 1, "result": {...}}  or  {"id": 1, "error": "..."}
//	event     {"event": "analysis", "data": {...}}
//
// Events are pushed while live analysis and reviews run. Every request gets
// one response with its id; network-bound ones (chess.com) may answer after
// requests sent later, so clients match by id, not by order.
package server

import (
	"encoding/json"
	"io"
	"sync"
)

type request struct {
	ID     int             `json:"id"`
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
}

type response struct {
	ID     int    `json:"id"`
	Result any    `json:"result,omitempty"`
	Error  string `json:"error,omitempty"`
}

type event struct {
	Event string `json:"event"`
	Data  any    `json:"data"`
}

// writer serialises output lines: responses and events come from different goroutines.
type writer struct {
	mu  sync.Mutex
	enc *json.Encoder
}

func newWriter(w io.Writer) *writer { return &writer{enc: json.NewEncoder(w)} }

func (w *writer) write(v any) {
	w.mu.Lock()
	defer w.mu.Unlock()
	w.enc.Encode(v)
}

func (w *writer) emit(name string, data any) { w.write(event{Event: name, Data: data}) }
