import AppKit
import SwiftUI

/// `CHESS_SHOT=out.png [CHESS_SHOT_PGN=game.pgn] [CHESS_SHOT_PLY=n] [CHESS_SHOT_FLIGHT_MS=ms] [CHESS_SHOT_CHESSCOM=user] [CHESS_SHOT_SELECT=e2] Chess`:
/// load the game, wait for the review, step to ply n (or list a chess.com
/// player's games), let the live engine settle, save the window as a PNG and
/// quit. With FLIGHT_MS it steps onto ply n live and shoots ms into its
/// celebration; with CHESS_SHOT_SAVE=name it saves the game first (an
/// empty name takes the suggested one), and with
/// CHESS_SHOT_OPEN_SAVED it then opens another save (point CHESS_HOME at a
/// temp folder). CHESS_SHOT_BOTS opens the bot picker; CHESS_SHOT_MATCH=bot
/// starts a 1+0 game against that bot with you as Black, and shoots after
/// the settle time; CHESS_SHOT_LINK=url opens a game link (following it if
/// live). CHESS_SHOT_PUZZLES opens puzzles; CHESS_SHOT_PUZZLE_SOLVE=n then
/// plays the next n solution moves, or CHESS_SHOT_PUZZLE_RETRY=n opens the
/// path's nth played tile again; CHESS_SHOT_PUZZLE_OPEN_GAME then opens the
/// newest save from there. CHESS_SHOT_TRY_MOVE (with CHESS_SHOT_LINK)
/// tries a move at a live game's end. CHESS_SHOT_QUICK=path also draws the
/// menu bar's board to that file; CHESS_SHOT_ENDING=win|draw|resign plays a bot
/// game's won or drawn ending before the settle time; CHESS_SHOT_REPLY=uci (with
/// CHESS_SHOT_MATCH) plays that reply, then CHESS_SHOT_LOOK_BACK steps back to the
/// start or CHESS_SHOT_PREMOVES=uci,uci queues premoves while the bot thinks; CHESS_SHOT_DEEPER presses Go deeper once the search is done;
/// CHESS_SHOT_SWITCH_TO=other.pgn (with
/// CHESS_SHOT_PGN) opens a second game two seconds in, goes back to the first,
/// and waits for both reviews (CHESS_SHOT_MIDWAY shoots while they run);
/// CHESS_SHOT_SETTINGS=list|edit|custom|engine|review|general
/// opens Settings (custom puts your last board and pieces on the board; a section name opens that section);
/// CHESS_SHOT_LAN=lobby|challenge|game|over the Local page (WindowShot+Lan). For checking the UI from a script.
@MainActor
enum WindowShot {
    private static let settle: Duration = .seconds(3)
    private nonisolated static let giveUp: Duration = .seconds(120)

    static var asked: Bool { ProcessInfo.processInfo.environment["CHESS_SHOT"] != nil }

    static func scheduleIfAsked(_ state: AppState) {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["CHESS_SHOT"] else { return }
        Task {
            let start = ContinuousClock.now
            func waitFor(_ ready: () -> Bool) async {
                while !ready(), ContinuousClock.now - start < giveUp { try? await Task.sleep(for: .milliseconds(200)) }
            }
            await waitFor { state.engineName != nil || state.engineProblem != nil }
            if let pgn = env["CHESS_SHOT_PGN"] {
                state.open(URL(fileURLWithPath: pgn))
                await waitFor { !state.tree.mainline.isEmpty }
                // Another game two seconds in, then back: the first one's review
                // carries on in the background and comes back on screen with its progress.
                if let second = env["CHESS_SHOT_SWITCH_TO"] {
                    let first = state.savedID
                    try? await Task.sleep(for: .seconds(2))
                    state.open(URL(fileURLWithPath: second))
                    await waitFor { state.savedID != first && state.review.id != nil }
                    try? await Task.sleep(for: .seconds(2))
                    if let row = state.savedGames.first(where: { $0.id == first }) { state.openSaved(row) }
                    let back = "back on the first game: review \(state.review.id.map(String.init) ?? "-") at \(state.review.verdicts.count) moves, \(state.backgroundReviews.count) in the background"
                    FileHandle.standardError.write(Data("chess shot: \(back)\n".utf8))
                }
                // CHESS_SHOT_MIDWAY shoots while the reviews are still running.
                if env["CHESS_SHOT_MIDWAY"] == nil {
                    await waitFor { state.backgroundReviews.isEmpty && (state.review.summary != nil || state.review.failed) }
                }
            }
            if let link = env["CHESS_SHOT_LINK"] {
                state.openLink(link)
                await waitFor { !state.tree.mainline.isEmpty || state.notice != nil }
                FileHandle.standardError.write(Data("chess shot: link opened · plies \(state.tree.mainline.count) · live \(state.following != nil) · \(state.notice ?? "ok")\n".utf8))
                // CHESS_SHOT_TRY_MOVE tries the first legal move at the live game's end, as a variation.
                if env["CHESS_SHOT_TRY_MOVE"] != nil {
                    await waitFor { state.position?.legal.isEmpty == false }
                    if let uci = state.position?.legal.first { state.play(uci) }
                    await waitFor { state.current != state.tree.gameEnd }
                }
            }
            if env["CHESS_SHOT_OPEN_SAVED"] != nil {
                // Swap the shown game for the newest save, as a sidebar click does.
                state.refreshSaved()
                if let row = state.savedGames.first(where: { $0.id != state.savedID }) ?? state.savedGames.first {
                    state.openSaved(row)
                }
                try? await Task.sleep(for: .milliseconds(300))
                FileHandle.standardError.write(Data("chess shot: opened save · depth \(state.liveDepth.map(String.init) ?? "-") · nodes \(state.live.analysis?.nodes ?? 0)\n".utf8))
            }
            let flightMS = env["CHESS_SHOT_FLIGHT_MS"].flatMap(Int.init)
            if let ply = env["CHESS_SHOT_PLY"].flatMap(Int.init) {
                let line = state.tree.mainline
                let target = flightMS == nil ? ply : ply - 1
                if target > 0, target <= line.count { state.go(to: line[target - 1]) }
            }
            if let flightMS {
                // Step onto the move live, and catch its celebration mid-flight.
                try? await Task.sleep(for: .milliseconds(300))
                state.forward()
                try? await Task.sleep(for: .milliseconds(flightMS))
                if let quick = env["CHESS_SHOT_QUICK"] { _ = await saveMenuApp(to: URL(fileURLWithPath: quick)) }
            let saved = save(to: URL(fileURLWithPath: out))
                FileHandle.standardError.write(Data("chess shot: \(saved ? out : "failed") · flight \(state.hero?.style == nil ? "none" : "\(state.hero!.style)") · celebration \(state.celebration != nil)\n".utf8))
                NSApp.terminate(nil)
                return
            }
            if let user = env["CHESS_SHOT_CHESSCOM"] {
                state.openImport(.chessCom)
                state.chessCom.username = user
                state.chessCom.fetch()
                await waitFor { !state.chessCom.games.isEmpty || state.chessCom.error != nil }
            }
            if env["CHESS_SHOT_BOTS"] != nil || env["CHESS_SHOT_MATCH"] != nil {
                state.openBotPicker()
                await waitFor { !state.bots.isEmpty }
            }
            // Restored before quitting: the switch is saved in the user's defaults.
            let barBefore = state.evalBarOnly
            let arrowsBefore = state.lineArrows
            if env["CHESS_SHOT_LINE_ARROWS"] != nil { state.setLineArrows(true) }
            let botBefore = (state.botChoice, state.clockChoice, state.colourChoice)
            if env["CHESS_SHOT_EVALBAR"] != nil { state.setEvalBarOnly(true) }
            if let bot = env["CHESS_SHOT_MATCH"] {
                state.botChoice = bot
                state.clockChoice = MatchClock(minutes: 1, increment: 0)
                state.colourChoice = .black
                state.startMatch()
                // Your reply once the bot has opened; then, while it thinks,
                // back to the start or a run of premoves.
                if let reply = env["CHESS_SHOT_REPLY"] {
                    await waitFor { state.match?.tip != GameTree.root && state.matchAllowsMove }
                    state.play(reply)
                    await waitFor { state.tree.mainline.count == 2 }
                    if env["CHESS_SHOT_LOOK_BACK"] != nil { state.first() }
                    for uci in (env["CHESS_SHOT_PREMOVES"] ?? "").split(separator: ",") {
                        state.attempt(from: Square.index(String(uci.prefix(2))), to: Square.index(String(uci.suffix(2))), dragged: false)
                    }
                }
            }
            // CHESS_SHOT_ENGINE=<engine id> searches every job on it, for this run only (picks aren't saved).
            if let id = env["CHESS_SHOT_ENGINE"] {
                await waitFor { state.engineInfo(id)?.installed == true }
                state.usePicks(EnginePicks(analysis: id, evalBar: id, review: id))
                await waitFor { state.live.analysis?.engine == id && state.live.analysis?.done == true }
            }
            // Restored before quitting, like the eval bar: the picks are saved in the user's defaults.
            let looksBefore = (state.theme, state.pieceSet, state.soundSet)
            if let look = env["CHESS_SHOT_SETTINGS"] { await showSettings(look, state) }
            if let step = env["CHESS_SHOT_LAN"] { await showLocal(step, state) }
            // CHESS_SHOT_OPEN=<title words> opens that saved game, as a click in the list does.
            if let words = env["CHESS_SHOT_OPEN"], let row = state.savedGames.first(where: { $0.title.contains(words) }) {
                state.openSaved(row)
            }
            // CHESS_SHOT_REVIEW_BOT=<title words> opens that bot game on Play and presses Review.
            if let words = env["CHESS_SHOT_REVIEW_BOT"], let row = state.botGames.first(where: { $0.title.contains(words) }) {
                state.openBotGame(row)
                state.reviewInGames()
            }
            if env["CHESS_SHOT_PUZZLES"] != nil {
                state.openPuzzles()
                await waitFor { state.puzzle?.phase == .solving }
                if let n = env["CHESS_SHOT_PUZZLE_RETRY"].flatMap(Int.init), n >= 1, n <= state.puzzleProgress.level.count {
                    let id = state.puzzleProgress.level[n - 1].id
                    state.retryPuzzle(id)
                    await waitFor { state.puzzle?.puzzle.id == id && state.puzzle?.phase == .solving }
                }
                // CHESS_SHOT_PUZZLE_OPEN_GAME then opens the newest save, as a sidebar click does.
                if env["CHESS_SHOT_PUZZLE_OPEN_GAME"] != nil, let row = state.savedGames.first {
                    state.openSaved(row)
                    try? await Task.sleep(for: .milliseconds(400))
                    FileHandle.standardError.write(Data("chess shot: opened a game from Puzzles · page \(state.page) · puzzle \(state.puzzle != nil)\n".utf8))
                }
                for _ in 0..<(env["CHESS_SHOT_PUZZLE_SOLVE"].flatMap(Int.init) ?? 0) {
                    guard let session = state.puzzle, let uci = session.expected else { break }
                    state.play(uci)
                    await waitFor { state.puzzle.map { $0.isOver || ($0.phase == .solving && $0.step > session.step) } ?? true }
                }
            }
            switch env["CHESS_SHOT_ENDING"] {
            case "win": state.throwConfetti(after: 0)
            case "draw": if let ply = state.lastMove { state.stampEnding(.draw, after: ply) }
            case "resign": if let ply = state.lastMove { state.stampEnding(.resigned, after: ply, loserIsWhite: false) }
            default: break
            }
            if env["CHESS_SHOT_DEEPER"] != nil {
                await waitFor { state.live.analysis?.done == true && state.live.analysis?.fen == state.fen }
                state.goDeeper()
            }
            if let square = env["CHESS_SHOT_SELECT"] {
                try? await Task.sleep(for: .milliseconds(400))
                state.tap(Square.index(square))
            }
            try? await Task.sleep(for: env["CHESS_SHOT_SETTLE_MS"].flatMap(Int.init).map { .milliseconds($0) } ?? settle)
            if let name = env["CHESS_SHOT_SAVE"] { state.saveGame(named: name) }
            if let quick = env["CHESS_SHOT_QUICK"] { _ = await saveMenuApp(to: URL(fileURLWithPath: quick)) }
            if let popout = env["CHESS_SHOT_POPOUT"] { _ = savePopout(to: URL(fileURLWithPath: popout)) }
            let saved = save(to: URL(fileURLWithPath: out))
            FileHandle.standardError.write(Data("chess shot: \(saved ? out : "failed") · engine \(state.engineName ?? state.engineProblem ?? "-") · plies \(state.tree.mainline.count) · reviewed \(state.review.verdicts.count) · stored searches \(state.live.finished.count) · depth \(state.liveDepth.map(String.init) ?? "-") · nodes \(state.live.analysis?.nodes ?? 0)\(matchLine(state)) · page \(state.page) · puzzle \(state.puzzle?.puzzle.id ?? "-") · following \(state.following != nil) · mainline \(state.tree.mainline.count) · on variation \(!state.tree.mainline.contains(state.current) && state.current != GameTree.root) · unseen \(state.unseenMoves) · clocks \(clockLine(state))\n".utf8))
            state.evalBarOnly = barBefore
            state.lineArrows = arrowsBefore
            (state.botChoice, state.clockChoice, state.colourChoice) = botBefore
            (state.theme, state.pieceSet, state.soundSet) = looksBefore
            NSApp.terminate(nil)
        }
    }

    /// Opens Appearance: "list", "edit" (a new board) or "custom" (your last board and pieces in use).
    private static func showSettings(_ look: String, _ state: AppState) async {
        state.open(.settings)
        // Changed once the panel is up, as a click would; in the same update the tiles draw stale.
        try? await Task.sleep(for: .milliseconds(600))
        switch look {
        case "edit": state.editingBoard = BoardEditor.blank(from: state.theme)
        case "custom":
            if let board = state.customBoards.last { state.theme = board }
            if let pieces = state.pieceSets.last { state.pieceSet = pieces }
        default: if let section = SettingsSection(rawValue: look) { state.settingsSection = section }
        }
    }

    /// Both clocks as the board shows them now, and whether one is running.
    private static func clockLine(_ state: AppState) -> String {
        let now = Date()
        let read = { (white: Bool) in ClockFace.format(state.clockReading(white: white, now: now)) }
        let seen = state.following.map { String(format: "%.0fs ago", now.timeIntervalSince($0.lastMoveSeen)) } ?? "-"
        return "w \(read(true)) b \(read(false)) running \(state.isTiming) last move seen \(seen) at tip \(state.isAtLiveTip)"
    }

    private static func matchLine(_ state: AppState) -> String {
        guard let match = state.match else { return "" }
        let looking = state.current == match.tip ? "at the last move" : "looking back"
        let moves = state.tree.mainline.compactMap { state.tree[$0].ply?.uci }.joined(separator: " ")
        return " · match \(match.opponent.name): \(match.outcome?.summary ?? "playing") after \(moves), \(looking), \(state.premoves.count) premoves"
    }

    static func save(to url: URL) -> Bool {
        guard let view = NSApp.windows.first(where: { $0.title == MainWindow.title })?.contentView else { return false }
        return write(view, to: url)
    }

    /// The menu bar app, drawn in a window of its own off screen, on the tab
    /// CHESS_SHOT_MENU_TAB names, with its own board: CHESS_SHOT_MENU_GAME
    /// opens the newest save there (the window's board stays as it is). Its
    /// tab is kept in a throwaway defaults suite so a shot never changes the
    /// tab you left open.
    private static func saveMenuApp(to url: URL) async -> Bool {
        let env = ProcessInfo.processInfo.environment
        let state = AppState.menu
        state.sounds.silent = true
        state.boot()
        for _ in 0..<50 where state.engineName == nil && state.engineProblem == nil {
            try? await Task.sleep(for: .milliseconds(200))
        }
        let tab = env["CHESS_SHOT_MENU_TAB"].flatMap(MenuTab.init) ?? .board
        if tab == .puzzles { state.openPuzzles() }
        if env["CHESS_SHOT_MENU_GAME"] != nil, let row = state.savedGames.first { state.openSaved(row) }
        try? await Task.sleep(for: .seconds(3))
        let suite = "chess-shot-\(ProcessInfo.processInfo.processIdentifier)"
        guard let defaults = UserDefaults(suiteName: suite) else { return false }
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(tab.rawValue, forKey: "menuTab")
        let host = NSHostingView(rootView: MenuApp().environment(state).defaultAppStorage(defaults))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        host.display()
        defer { window.orderOut(nil) }
        return write(host, to: url)
    }

    /// The popped-out window, title bar and all, drawn off screen.
    private static func savePopout(to url: URL) -> Bool {
        let window = MenuPopout.make()
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        guard let frame = window.contentView?.superview else { return false }
        frame.layoutSubtreeIfNeeded()
        frame.display()
        return write(frame, to: url)
    }

    private static func write(_ view: NSView, to url: URL) -> Bool {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: url)) != nil
    }
}
