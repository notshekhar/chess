// Package online holds the shapes shared by the chess sites we read games
// from (chess.com, Lichess), so the app lists and opens them the same way.
package online

// Player is one side of a game.
type Player struct {
	Username string `json:"username"`
	Rating   int    `json:"rating"`
	Result   string `json:"result"` // chess.com's words: "win", "checkmated", "resigned", "timeout", "agreed", …
}

// Game is one game in a player's list.
type Game struct {
	URL       string `json:"url"`
	PGN       string `json:"pgn"`
	TimeClass string `json:"time_class"` // "bullet", "blitz", "rapid", "daily"
	EndTime   int64  `json:"end_time"`   // unix seconds
	Rules     string `json:"rules"`      // "chess" for standard games
	White     Player `json:"white"`
	Black     Player `json:"black"`
}

// Month is one page of a player's standard games, newest first.
type Month struct {
	Label   string `json:"label"` // "2026/12" on chess.com
	Games   []Game `json:"games"`
	HasMore bool   `json:"hasMore"` // an older page exists
}

// Fetched is one game opened from a link: its PGN so far, and whether it is
// still being played, so the app can keep following it.
type Fetched struct {
	PGN   string `json:"pgn"`
	Live  bool   `json:"live"`
	White string `json:"white"` // usernames, so the board can turn to the user's side
	Black string `json:"black"`
	// LastMoveAt is when the last move was played (unix ms), when the site
	// says, so a live clock runs from the real moment; 0 when it doesn't.
	LastMoveAt int64 `json:"lastMoveAt"`
}
