# Chess — notes for agents

- Build: `./scripts/build-app.sh` (Go engine + SwiftUI app). Dev: `go build -o bin/chess-engine ./cmd/chess-engine`,
  then `cd app && swift run` (the app finds `../bin/chess-engine`, or set `CHESS_ENGINE`).
- Check: `go vet ./... && go test ./...`, `cd app && swift build && .build/debug/Chess --selfcheck`.
- UI changes are checked on screen with `CHESS_SHOT` (see README), not by reading code.
- Saved games live in `~/.chess/games.sqlite`; tests and self-checks use a temp folder (`CHESS_HOME`), never the real one.
- Release: push a `vX.Y.Z` tag (only when asked). `install.sh` must keep passing `bash -n` and `shellcheck`.
- All chess rules live in Go (`internal/game`); the app never decides legality itself.
- The app has no Swift dependencies. Keep it that way.
- `cp` is aliased to `cp -i` on this Mac: scripts use `/bin/cp`.
- Pieces are the Chessnut set (Apache 2.0, licence in `app/Licenses/`). Sounds come from
  `go run ./scripts/sounds app/Sounds`: edit the generator, never drop in recorded or copied audio.
