# Chess

A chess analysis board for macOS: a violet board, flat pieces and quick
piece slides, game review with move verdicts and a brilliant-move
celebration, bots to play, and Stockfish running locally.
Paste or open a game, step through it, play your own lines on the board.

SwiftUI app + a Go backend (`chess-engine`) that owns the chess rules, PGN
loading and Stockfish. The app starts the backend as a child process and
talks to it over stdin/stdout; nothing listens on a port.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/notshekhar/chess/main/install.sh | bash
```

Puts `Chess.app` in `/Applications`, installs Stockfish with Homebrew if it's
missing, and starts Chess. Needs macOS 14+. Flags: `--version vX.Y.Z`,
`--source` (build from the repo; needs Go and the Command Line Tools),
`--uninstall` (keeps your saved games), `--no-launch`. Re-run to upgrade.

From a checkout: `./scripts/build-app.sh` → `build/app.noindex/Chess.app`.

## Use it

- **⌘I** paste a PGN or FEN · **⇧⌘I** pick a chess.com player's game ·
  **⌥⌘I** pick a Lichess player's game · **⇧⌘V** load straight from the clipboard · **⌘O** open a `.pgn` ·
  **⌘N** new board · or drop a `.pgn` on the window.
- **Chess.com**: type a username to list their games newest first (from
  chess.com's public API, no login), "Load older months" for more. Clicking
  one loads it from that player's side and reviews it. Or paste a game link
  (`chess.com/game/live/123…`, daily and analysis links too): the game page
  says who played, and the game comes from their monthly archive. Event
  links (`chess.com/events/<event>/<round>/<White>-<Black>`) load from
  chess.com's events API, clocks included.
- **Lichess**: a username lists their recent games (25 a page), or paste a
  game link (`lichess.org/AbCd1234`) or a broadcast/study game link.
- **Live games**: a link to a game still being played (a chess.com event
  game, a Lichess game or broadcast) opens on its latest move and is
  followed: new moves arrive every 5 s, a red **LIVE** pill shows in the top
  bar (click it to stop), and you can analyse anywhere in the game meanwhile.
  The review is redone each minute and in full when the game ends. A
  chess.com player's own live game can't be followed: chess.com only
  publishes it once it's over.
- **Play bot** (**⌘P**): pick one of 12 bots, Pebble (≈250) to Stockfish
  (3200), each with its rating; a clock (1+0 to 30+0, with increments such as 10+15) and
  your colour. The game runs on real clocks: the bot takes a random think
  time per move (quick in the opening, now and then a long think) and never
  looks at its own clock, so it can lose on time, and so can you. From 1400
  up the bots are Stockfish's own UCI_Elo; below that they sample Stockfish's
  top moves at low depth with a chance of a random move (ratings estimated).
  The live engine is switched off while you play and back on after; when
  the game ends the review runs, so the full analysis is there. Resign,
  Rematch, or pick another bot from the card above the engine.
  **Premoves**: while the bot thinks, move one of your pieces anywhere it
  could go (its squares turn red); it's played the instant the bot moves if
  it's legal then, otherwise dropped. Esc, a right-click or a click on an
  empty square takes it back.
- **⌘S** asks for a name (a chess.com game suggests "vs <opponent>"),
  then saves the game as it stands to `~/.chess/games.sqlite`: every
  variation, the move you're on, the review (finished or not) and every
  engine search so far. Reopening shows it all at once; Stockfish only runs
  on positions it hasn't searched (new lines), or for more depth or lines
  than were stored. Saving again updates the same game (under the name you give).
  The sidebar (**⌘B** to show or hide) lists every saved game, with a
  filter; click one to reopen it, right-click to delete.
- **Menu bar**: the knight opens a quick board on the same game, with both
  clocks, New game, the engine's view, a box for a PGN, FEN or chess.com link, and Save. Closing
  the window takes Chess out of the Dock but keeps it in the menu bar; Quit
  there (or ⌘Q) quits.
- **← →** step, **↑ ↓** start/end (also from an empty filter box; click the board to leave a box), **F** flip, **Space** engine on/off,
  **X** go deeper, **M** mute, **Esc** clear arrows and selection.
- Click or drag pieces to move. A move that differs from the game becomes a
  variation; click any move in the list or the eval graph to go there.
- Right-drag draws an arrow, right-click marks a square, a left click clears them.
- Click a move in an engine line to play the line up to it.

## What you see

- **Board**: last move tinted, legal-move dots, check glow, the engine's best
  move as a white arrow with a lightning badge, and the review's verdict as a
  badge on the square moved to (checkmate gets a badge on each king).
- **Player bars**: name, rating, the pieces each side has captured with the
  material lead, and a clock on the right, lit for the side to move: a
  loaded game's clock at the shown move (from `[%clk]` and `TimeControl`),
  or, while you play out a line, the time each side has used, ticking.
- **Move times**: beside each move pair, how long each move took with a bar
  scaled to the game's longest think, as chess.com shows them (from the
  clocks plus increment, or timed as you play).
- **Celebrations**, as on the site: a brilliant move's piece *slams* (lifts,
  hangs, drops at 620 ms; the board stays still) while the board dims except the
  squares it crosses; on landing a teal wave runs out over the squares of the
  landing square's colour (75 ms a square), lifting the dim, and a
  "BRILLIANT" label slides out of the badge (timings from the site's board
  shaders, `Board/BrilliantCelebration.swift`); a great move's piece *spins*
  one turn on its way. Each has the site's
  run-up and landing sounds.
- **Move ideas**: one sentence per reviewed move (development, centre,
  castling, trades, material won, new attacks, saving a piece, or for a
  mistake what it loses and what was better, shown as a green arrow). Worked
  out from the board and Stockfish's lines in `internal/review/ideas.go`.
- **Sounds**, played as the site plays them: one per move (checkmate › check ›
  promotion › castle › capture › move), a run-up and landing for brilliant
  moves, game start on load, and a warning when a clock drops to 20 s.
- **Eval bar** beside the board, from the live engine (or the review).
- **Stockfish card**: eval, depth (stops at 18, **Go deeper** takes it to 20), 1–5
  lines, on/off.
- **Game card** (loaded games): who won and how, the eval graph with notable
  moves marked, and each side's accuracy and tally (!! ! 👍 👎 ? ??).
- **Moves**: numbered pairs, variations under the move they replace.

The review runs in the background as soon as a game loads (depth 16,
MultiPV 2, on its own Stockfish process so the live engine never waits).
Verdicts use chess-tutor's rules (ported from its `coach` package), with
Lichess' win-percent curve for accuracy.

## Release

Push a `vX.Y.Z` tag: `.github/workflows/release.yml` builds a universal
(arm64 + x86_64) app with the tag as its version, smoke-tests it and
publishes `Chess-macos.zip` (+ `.sha256`), which `install.sh` downloads.
`ci.yml` runs the Go tests (with Stockfish), the app's self-check and the
bundle on every push and pull request.

## Layout

```
cmd/chess-engine/   the backend binary (stdio JSON lines)
internal/chess       move generation, SAN, FEN (from chess-tutor)
internal/engine      one Stockfish process over UCI (from chess-tutor)
internal/pgn         reads one pasted/opened PGN: tags, mainline, clocks
internal/game        load / inspect / play: the app's only chess rules
internal/review      move verdicts and the full-game review
internal/bot         bot levels, move choice and think times
internal/chesscom    a player's games from chess.com's public API
internal/lichess     a player's games and game/broadcast links from Lichess
internal/online      the game and player shapes both sites share
internal/server      the stdio protocol, live analysis, review jobs
app/                 the SwiftUI app (Package.swift, no dependencies; SQLite ships with macOS)
scripts/             build-app.sh, make-icon.swift
install.sh           the curl | bash installer
```

## Check it

```bash
go vet ./... && go test ./...           # needs stockfish on PATH for the engine tests
(cd app && swift build && .build/debug/Chess --selfcheck)
CHESS_SHOT=/tmp/shot.png CHESS_SHOT_PGN=game.pgn CHESS_SHOT_PLY=20 \
  build/app.noindex/Chess.app/Contents/MacOS/Chess   # screenshot and quit
```

## Artwork

- **Pieces** (`app/Sources/Chess/Board/PieceArt.swift`): the Chessnut set by
  Alexis Luengas ([LexLuengas/chessnut-pieces](https://github.com/LexLuengas/chessnut-pieces)),
  Apache 2.0. Its licence is in `app/Licenses/` and ships inside the app.
- **Sounds** (`app/Sounds/*.wav`): synthesized from scratch by
  `go run ./scripts/sounds app/Sounds`, no recordings. Change a sound there and
  regenerate.
- **Board colours**: our own (`Board/BoardTheme.swift`).
