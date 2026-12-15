# Chess

A chess analysis board for macOS, made to look and move like
[taketaketake.com](https://taketaketake.com)'s: the violet "Royal" board,
its "clean" pieces and 150 ms piece slides, with Stockfish running locally.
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

- **The window** is laid out like loop's desktop app: an icon rail down the
  left edge for the places (**⌘1** Analyse, **⌘2** Play a bot, **⌘3**
  Puzzles, **⌘4** Play on this network, Settings at the foot), the page's
  games panel beside it (**⌘B**), and a top strip with where you are as a
  breadcrumb ("Analyse / Carlsen vs Nakamura") and only this game's actions.
  **Each page is its own board**: Analyse, Play, Local and Puzzles each keep
  their game, position and review as you left them, and a bot or network
  game keeps going (bot replies, their moves, clocks) while you're on
  another page. Each has its own games panel: Analyse lists your saved
  games (with New game, paste, chess.com and Lichess), Play your bot games,
  Local your network games. Puzzles lists every puzzle you've tried
  (solved or missed, its rating, your rating's change; click to try it
  again) under Next puzzle and Daily puzzle, and Settings lists its sections.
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
  followed: new moves arrive every 3 s, the side to move's clock runs
  (from the real time of the last move where Lichess gives it), a red
  **LIVE** pill shows in the top bar (click it to stop; ↻ beside it syncs
  now), and you can analyse anywhere meanwhile; when a new move is played
  the board jumps to it, wherever you were. The players' moves are
  always the mainline: a move you try, even at the latest position, is a
  variation, saved with the game. The review keeps up move by move without
  starting over. Switch to another game and a live one keeps syncing in the
  background: the games list marks it with a red dot and counts the moves
  you haven't seen (**+3**); it follows again when you open it, until it
  ends. A live game open in the window or the menu bar app syncs only
  there, never twice. A chess.com player's own live game can't be followed: chess.com
  only publishes it once it's over.
- **Play on this network** (⌘4): turn on **Be visible** and everyone on
  the same Wi-Fi with Chess open and visible shows up (Bonjour,
  `_chessboard._tcp`, port 47123), with their local IP; yours is at the top
  (click your name to change it). Pick a clock (or **No clock**) and a
  colour, then **Challenge**: they get **Accept** / **Decline** for 60 s, and
  the menu bar knight shows **VS**. Where a network hides people from each
  other, type their IP under **Connect by address**. In the game there's no
  engine, eval bar or review, just **Offer draw**, **+ Time** (give them 1,
  2 or 5 more minutes; added on both apps at once), **Resign** (asks once
  more) and **Abort** before both have moved; the dot by their name says
  whether they're connected. The game is saved the moment it's accepted and
  after every move, and each side's app checks every move with the Go rules.
  If either side quits or drops off, both clocks stop; it picks up with
  **Resume** under **Unfinished games** (missed moves catch up), and after a
  minute away you can claim the win. When it ends: **Review** (a saved copy,
  reviewed on Analyse, as for bot games), **Rematch** (colours swap), and
  the game lists in Local's **Local games** panel. macOS asks
  once for Local Network permission the first time you turn it on.
- **Imported games** keep the game as played: moves tried after its last
  move are variations too. A game that ends without a mate gets its stamp
  and a chime, live or when you step onto its last move: **DRAW** half
  white, half black; **RESIGNS** or **TIME** in the losing side's colour,
  the wave running out from that side's king.
- **Play bot** (**⌘P**): pick one of 12 bots, Pebble (≈250) to Stockfish
  (3200), each with its rating; a clock (1+0 to 30+0, with increments such as 10+15) and
  your colour. The game runs on real clocks: the bot takes a random think
  time per move (quick in the opening, now and then a long think) and never
  looks at its own clock, so it can lose on time, and so can you. Arrow back
  through the game any time: the clocks keep running, the card still says
  whose move it is, and the bot's move brings the board back to the game. From 1400
  up the bots are Stockfish's own UCI_Elo; below that they sample Stockfish's
  top moves at low depth with a chance of a random move (ratings estimated).
  Play never shows the engine, eval bar or review (turn on **Eval bar** in
  the engine card, or ⇧⌘B, to keep just the bar moving on Analyse with the
  engine off: Stockfish searches one line quietly, no lines or arrows;
  never during an unsolved puzzle). **Draw** offers the bot a draw, once a
  move: it takes it only when Stockfish scores the position 0.0 (under 5
  centipawns either way, `bot.AcceptsDraw`). Resign, Rematch, or pick
  another bot from the card beside the board. A bot game is on Play's list
  from its first move and saved after every move: quit and it's back on
  Play's board at the next launch. On your move your clock ran on while the
  app was closed (so you may have lost on time); on the bot's, its clock
  waited and it thinks again. Winning
  throws confetti over the board with the trackpad rumble; a draw gets the effect in
  grey and a DRAW stamp that settles with a wobble. When it ends, a card on the board says how, and the
  game is kept in Play's **Bot games** list ("Won vs Club", a green, red or
  grey dot); click one to see it again on Play. **Review** (on that card or
  a game from the list) copies the game into your saved games once and opens
  it on Analyse, reviewed; Review again lands on the same copy
  (`games.copy_of`). Bot games live in the same table as saves
  (`games.kind = 'bot'`).
  **Premoves**, as on chess.com: while the bot thinks, move your pieces
  ahead, as many moves as you like, each only to a square one bot move
  could make it legal on (lichess.org's rule: not through two pieces or your
  own, not onto your own piece unless the bot can take it first; ported
  with lichess's own test positions). Each piece is drawn where it goes (its
  squares turn red), so you can premove it on again. They're played in
  order, one each time the bot moves; the first that isn't legal then drops
  the rest. Esc, a right-click or a click on an empty square takes them all back.
- **Puzzles** (**⇧⌘P** or **⌘3**): 6,240 Lichess puzzles (CC0) built into
  the engine, 240 in every 100 points of rating from 400 to 2999. You get
  one near your puzzle rating (Elo against the puzzle's, starting at 1500,
  moving fast for your first 40 then settling); the opponent's move plays,
  then you find the rest. A wrong move is taken back and you can try again,
  but only a clean solve counts: a miss, a hint (the piece, then the move)
  or the solution counts as failed, and only a puzzle's first try moves the
  rating. Any mate solves it, as on Lichess. A solve gets the brilliant move's board effect in green (the board dims but for the last move's path, a wave runs out from its square, the brilliant chime plays), then a Solved card on the board with the rating change, Analyse and Next puzzle (× closes it to look at the board). The panel shows your rating and
  its last change, a day streak, puzzles solved, and the level as a path of
  20 tiles (ticks, crosses, the next one lit); Restart (⌘R) takes it back to its first position any time without counting twice; pick a theme (mate in 1–3,
  fork, pin, skewer…), or the calendar for today's puzzle. The circled arrow in the panel's header starts over: it asks first, then clears every result, so the rating is 1500 again and the path is back at tile 1 (saved games stay). The engine and
  clocks are off while you solve; Analyse opens the finished puzzle with
  both. Results live in `~/.chess/games.sqlite` (`puzzle_attempts`).
- **Checkmate**, in any game (played, or stepped onto): the brilliant
  move's board effect in gold around the mating move, a CHECKMATE stamp
  dropping onto the board as the wave starts with the same chime as a solved
  puzzle, and a rumble on the Force
  Touch trackpad (five quick pulses; macOS plays them only while a finger
  rests on the trackpad). The board itself never shakes.
- **Saving**: imported games (pasted, opened, chess.com, Lichess) are saved
  as they come in, and a saved or bot game saves itself from then on (moves,
  variations, analysis, the review, where you were), so only a game never
  saved has a Save button.
- **⌘S** asks for a name (a chess.com game suggests "vs <opponent>"),
  then saves the game as it stands to `~/.chess/games.sqlite`: every
  variation, the move you're on, the review (finished or not) and every
  engine search so far. Reopening shows it all at once; Stockfish only runs
  on positions it hasn't searched (new lines), or for more depth or lines
  than were stored. Saving again updates the same game (under the name you give).
  The games panel (**⌘B** to show or hide) lists the page's games with
  their count, newest first, with a filter; click one to reopen it on that
  page, right-click to delete.
- **Menu bar**: the knight opens a small Chess app of its own. It has its
  own board, game, engine, page and puzzles, so nothing you do there moves
  the window, and the window doesn't move it. They share your games (saves,
  bot games, live games and their unseen moves) and your settings. Tabs
  along the bottom:
  - **Games**: one box for a PGN, FEN or chess.com/Lichess link (Return
    loads it, the clipboard button loads what's copied), New game, then
    every game under All / Saved / Bots, live ones marked with a pulsing
    dot and their unseen moves. Opening one puts it on this app's board.
  - **Board**: its game with both clocks, the engine's view, the moves to
    step through, Save, and a button that opens the game in the window.
  - **Moves**: the game's moves with their variations beside a small board
    and both clocks; click any move to jump to it.
  - **Puzzles**: opening the tab starts puzzles here: your rating, streak
    and solves, the puzzle, and hint, solution, restart and next.

  **Pop out** (the button at the top) puts the app in its own small window
  that stays on top of every other window, on every Space. While it's out,
  clicking the knight brings it to the front instead of dropping down;
  close it (its ✕) and the knight drops the app down again.

  While a game is live the top bar shows the LIVE pill and a sync button,
  the Board tab has a red dot, Games has one when there are moves you
  haven't seen, and the menu bar shows "LIVE" or "+3" next to the knight.
  Each live game remembers how far into it you've looked; "+N" is how
  many moves it has past that. Whichever board polls it (the window, the
  menu bar app, or the background sync) reports the same length, so a move
  is never missed or counted twice. Looking at the game — the window in
  front, the menu bar app dropped down or popped out — marks it seen.
  Closing the window takes Chess out of the Dock but keeps it in the menu
  bar; Quit there (or ⌘Q) quits.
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
  **Arrows for every line** (⇧⌘A, in the engine card's slider menu, or in
  Settings) adds the 2nd to 5th best moves too, fainter with each rank
  and numbered; how many follows the number of engine lines.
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
  shaders, `Board/BrilliantCelebration.swift`); a great move's piece *glides*
  in a low arc (it never turns in the air) and a short violet wave lights
  the squares around where it lands, nothing dimmed. Each has the site's
  run-up and landing sounds.
- **Move ideas**: one sentence per reviewed move (development, centre,
  castling, trades, material won, new attacks, saving a piece, or for a
  mistake what it loses and what was better, shown as a green arrow). Worked
  out from the board and Stockfish's lines in `internal/review/ideas.go`.
- **Engines**: besides the Stockfish on the Mac, `chess-engine` downloads
  official Mac builds from Stockfish's GitHub releases (the newest
  `stockfish-dev-*` prerelease is the 20 preview; the universal build since
  19, Apple Silicon or AVX2 → SSE4.1 → plain x86-64 before it, each tried
  until one answers the UCI handshake) and Stockfish 19 Lite (the npm
  `stockfish` package's small-network WebAssembly build, 1.7 MB from unpkg,
  run with Node.js). A download replaces what was there only once it runs.
  They live in `$CHESS_HOME/engines/<id>/` (default `~/.chess/engines`).
  The live search and the review each run on the engine picked for them
  (a pick that isn't installed falls back to the installed Stockfish); the
  bots always play the installed one. Searches are kept per engine: a
  stored search by another engine is never reused. `internal/engines`.
- **Settings** (**⌘,**, the gear at the rail's foot) is its own page, its
  sections in the panel: **Appearance** (board colours, pieces and sounds),
  **Engine** (on/off, eval bar, 1–5 lines, arrows for every line; for
  each job an engine and a depth: the analysis (Go deeper uses its engine
  and goes to its own depth), the eval bar's quiet search with the engine
  off, and the review (10–24; a 90-move game took 10 s at 14, 32 s at 18,
  2 min 17 s at 22 here); and whether the review shows book moves), **Engines** (Stockfish versions to download, update or
  remove: the 20 preview (today's development build), 19, 19 Lite, 18,
  17.1, 17 and 16.1; see below) and **General** (sounds), with a big preview board on the
  right in what you've picked and buttons to hear each sound. Each list has a **+** for your own:
  - a **board**: a name and four colours (light and dark squares, the
    last-move tint on each), from swatches or typed as hex, drawn live on the preview;
  - **pieces**: a folder of twelve images named `wK wQ wR wB wN wP bK bQ bR
    bB bN bP` (.svg or .png); all twelve are needed;
  - **sounds**: a folder with any of `move capture castle check checkmate
    promotion game-start low-on-time` (.wav .mp3 .m4a .aiff .caf); missing
    ones stay the built-in ones. The brilliant and great-move run-ups and
    landings, and the celebration chime, always stay the built-in ones.

  Yours live in `~/.chess` (`boards.json`, `pieces/<name>/`,
  `sounds/<name>/`; folders are copied in, so they outlast the one you
  picked).
- **Sounds**, played as the site plays them: one per move (checkmate › check ›
  promotion › castle › capture › move), a run-up and landing for brilliant
  moves, game start on load, and a warning when a clock drops to 20 s.
- **Eval bar** beside the board, from the live engine (or the review).
- **Review**: each side's accuracy and a **game rating**, the rating that
  game's play looks like. It's a model fitted on 92,517 rated lichess games
  (accuracy, centipawn loss and game length, one model per time control);
  on games it wasn't fitted on it's off by about 200 points on average, so
  read it as a rough guide. The review searches every position to depth 18
  on five Stockfish engines at once: an 85-ply game takes about 27 s.
  **Review again** (↻ on the card) reruns it.
- **Reviews run in the background**: open another game and a saved game's
  review carries on; the games list shows a ring and percent on every game
  being reviewed, and opening one again shows its review where it's got to.
  Finished reviews are written into their game, and one cut short picks up
  where it was. The review you asked for last runs first; the one it pauses
  carries on after it. Reviews share every position already searched, so
  a rerun or a grown live game only searches what's new.
- **Stockfish card**: eval, depth (stops at 18, **Go deeper** takes it to 20, keeping the depth-18 lines up while Stockfish, which can only restart a search, climbs back past them), 1–5
  lines, on/off.
- **Game card** (loaded games): who won and how, the eval graph with notable
  moves marked, and each side's accuracy and tally (!! ! 👍 📖 👎 ? ✕ ??).
- **Moves**: numbered pairs, variations under the move they replace.

The review runs in the background as soon as a game loads (depth 18,
MultiPV 2, on its own Stockfish process so the live engine never waits).
Every rule, with examples, is in [MOVE_RATINGS.md](MOVE_RATINGS.md).
Verdicts follow Chess.com's published rules, rebuilt from their help pages
and the open reviewers (WintrChess, En Croissant, open-brilly-finder):

- **Forced**: the only legal move.
- **Book** (only with Settings → Review → "Show book moves", off by
  default): the position after the move is in Lichess's opening set
  (`internal/opening`, CC0, about 3,900 named openings); the comment names
  the opening. Every move is graded as usual and theory is only tagged
  with its opening, so the switch changes what shows without a new review.
- **Brilliant**: the engine's own move that newly offers a knight, bishop,
  rook or queen the opponent can take for 2+ points, anywhere on the board
  (a quiet move that leaves a rook hanging counts); not losing after it,
  the second-best move wouldn't have kept you +7 (unless the move keeps a
  forced mate: Chess.com marks those), not escaping check, promoting or
  moving a hanging piece to safety.
- **Great**: the engine's move when the second-best gives away 10+
  expected points, never for taking a free piece.
- **Best / Excellent / Good / Inaccuracy / Mistake / Blunder**: the
  engine's move, then expected points lost under 2 / 5 / 10 / 20 / above
  (Chess.com's bands, on 0..100). Expected points use WintrChess's
  approximation of Chess.com's curve, `1/(1+e^(-0.0035·cp))`; accuracy
  stays on Lichess' win-percent curve. A blunder must
  also lose material or the game (as since Chess.com's Review V2): walk
  into mate, or end the engine's next six plies a pawn or more down on the
  best line; otherwise it's a mistake.
- **Miss**: your opponent's last move gave away 10+ expected points, you were 70%+
  to win, and your move gave away a mistake's worth.

Chess.com's rating-based leniency isn't copied: its formula is private.

Saved reviews carry the rules' version; one from older rules is redone
when its game opens. Research and sources: `docs/chess/brilliant-moves.md`
in the notes folder.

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
internal/opening     opening names and book positions (Lichess's CC0 set)
internal/bot         bot levels, move choice and think times
internal/puzzle      the shipped puzzles (puzzles.tsv, embedded) and picking the next one
internal/chesscom    a player's games from chess.com's public API
internal/lichess     a player's games and game/broadcast links from Lichess
internal/online      the game and player shapes both sites share
internal/server      the stdio protocol, live analysis, review jobs
app/                 the SwiftUI app (Package.swift, no dependencies; SQLite ships with macOS)
scripts/             build-app.sh, make-icon.swift, puzzles (picks puzzles.tsv from the Lichess database)
install.sh           the curl | bash installer
```

## Check it

```bash
go vet ./... && go test ./...           # needs stockfish on PATH for the engine tests
(cd app && swift build && .build/debug/Chess --selfcheck)
CHESS_SHOT=/tmp/shot.png CHESS_SHOT_PGN=game.pgn CHESS_SHOT_PLY=20 \
  build/app.noindex/Chess.app/Contents/MacOS/Chess   # screenshot and quit
# CHESS_SHOT_PUZZLES=1 [CHESS_SHOT_PUZZLE_SOLVE=n] [CHESS_SHOT_PUZZLE_RETRY=n] opens puzzles (plays n solution moves; opens played tile n again);
# CHESS_SHOT_LINE_ARROWS=1 turns on every line's arrow for the shot.
# CHESS_SHOT_OPEN=<title words> opens that saved game; the log line ends with both clocks.
# CHESS_SHOT_REVIEW_BOT=<title words> opens that bot game on Play and presses Review.
# CHESS_SHOT_QUICK=/tmp/quick.png also draws the menu bar app, on CHESS_SHOT_MENU_TAB=games|board|puzzles;
# CHESS_SHOT_MENU_GAME=1 opens the newest save on its board.
# CHESS_SHOT_SETTINGS=list|edit|custom|engine|engines|general opens Settings, or that section (point CHESS_HOME at a temp folder).
# CHESS_SHOT_ENGINE=<engine id> searches on that downloaded engine for the run (sf-19-lite, sf-preview…; temp CHESS_HOME).
# CHESS_SHOT_LAN=lobby|challenge|game|over opens Local play against a second app on loopback, no Bonjour (temp CHESS_HOME).
```

To refresh the puzzles: download `lichess_db_puzzle.csv.zst` from
database.lichess.org, then
`zstd -dc lichess_db_puzzle.csv.zst | go run ./scripts/puzzles > internal/puzzle/puzzles.tsv`
(the test plays every puzzle through, so a bad line can't ship).

## Artwork

The piece SVGs (`app/Sources/Chess/Board/PieceArt.swift`) are Take Take
Take's "clean" set, the board colours are their themes, and the sounds
(`app/Sounds/*.wav`: move, capture, castle, check, checkmate, promotion,
brilliant, cinematic, game start, low on time) are theirs, all copied from
taketaketake.com for personal use. They are not ours to publish: replace
them before making this repo public.
