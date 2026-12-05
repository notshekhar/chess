import AppKit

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
/// live). For checking the UI from a script.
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
                await waitFor { state.review.summary != nil || state.review.failed }
            }
            if let link = env["CHESS_SHOT_LINK"] {
                state.openLink(link)
                await waitFor { !state.tree.mainline.isEmpty || state.notice != nil }
                FileHandle.standardError.write(Data("chess shot: link opened · plies \(state.tree.mainline.count) · live \(state.following != nil) · \(state.notice ?? "ok")\n".utf8))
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
            if let bot = env["CHESS_SHOT_MATCH"] {
                state.botChoice = bot
                state.clockChoice = MatchClock(minutes: 1, increment: 0)
                state.colourChoice = .black
                state.startMatch()
            }
            if let square = env["CHESS_SHOT_SELECT"] {
                try? await Task.sleep(for: .milliseconds(400))
                state.tap(Square.index(square))
            }
            try? await Task.sleep(for: env["CHESS_SHOT_SETTLE_MS"].flatMap(Int.init).map { .milliseconds($0) } ?? settle)
            if let name = env["CHESS_SHOT_SAVE"] { state.saveGame(named: name) }
            let saved = save(to: URL(fileURLWithPath: out))
            FileHandle.standardError.write(Data("chess shot: \(saved ? out : "failed") · engine \(state.engineName ?? state.engineProblem ?? "-") · plies \(state.tree.mainline.count) · reviewed \(state.review.verdicts.count) · stored searches \(state.live.finished.count) · depth \(state.liveDepth.map(String.init) ?? "-") · nodes \(state.live.analysis?.nodes ?? 0)\(matchLine(state)) · following \(state.following != nil)\n".utf8))
            NSApp.terminate(nil)
        }
    }

    private static func matchLine(_ state: AppState) -> String {
        guard let match = state.match else { return "" }
        return " · match \(match.bot.name): \(match.outcome?.summary ?? "playing") after \(state.tree.mainline.count) plies"
    }

    static func save(to url: URL) -> Bool {
        guard let view = NSApp.windows.first(where: { $0.title == MainWindow.title })?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: url)) != nil
    }
}
