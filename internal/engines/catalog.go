// Package engines is the list of chess engines the app can use: the
// Stockfish installed on the Mac, official Stockfish releases and today's
// development build downloaded from GitHub, and Stockfish Lite (the
// small-network WebAssembly build) run under Node. Downloaded engines live
// in <home>/engines/<id>/.
package engines

// System is the Stockfish installed on the Mac (Homebrew), the default.
const System = "stockfish"

// kind is where an engine comes from.
type kind int

const (
	installed kind = iota // on the Mac already, found by engine.Find
	release               // an official Stockfish release on GitHub
	preview               // the newest development build on GitHub
	lite                  // the npm "stockfish" package's lite build, under Node
)

// Entry is one engine the app offers.
type Entry struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Detail string `json:"detail"`
	Size   string `json:"size,omitempty"` // the download, as GitHub listed it on 2026-12-07
	tag    string // the GitHub release a release engine comes from
	kind   kind
}

// List is every engine offered, the installed Stockfish first, newest release next.
var List = []Entry{
	{ID: System, Name: "Installed Stockfish", Detail: "The one on this Mac (brew install stockfish)", kind: installed},
	{ID: "sf-preview", Name: "Stockfish 20 preview", Detail: "Today's development build: newest, not released yet", Size: "88 MB", kind: preview},
	{ID: "sf-19", Name: "Stockfish 19", Detail: "Official release, September 2026", Size: "78 MB", tag: "sf_19", kind: release},
	{ID: "sf-19-lite", Name: "Stockfish 19 Lite", Detail: "Small network: about twice as fast, a little weaker. Runs on Node.js", Size: "1.7 MB", kind: lite},
	{ID: "sf-18", Name: "Stockfish 18", Detail: "Official release, January 2026", Size: "109 MB", tag: "sf_18", kind: release},
	{ID: "sf-17.1", Name: "Stockfish 17.1", Detail: "Official release, March 2025", Size: "77 MB", tag: "sf_17.1", kind: release},
	{ID: "sf-17", Name: "Stockfish 17", Detail: "Official release, September 2024", Size: "76 MB", tag: "sf_17", kind: release},
	{ID: "sf-16.1", Name: "Stockfish 16.1", Detail: "Official release, February 2024", Size: "67 MB", tag: "sf_16.1", kind: release},
}

// Find returns the entry with id.
func Find(id string) (Entry, bool) {
	for _, e := range List {
		if e.ID == id {
			return e, true
		}
	}
	return Entry{}, false
}
