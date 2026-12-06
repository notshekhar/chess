import Foundation

/// Each page keeps its own board (BoardSlot): turning pages never changes
/// another page's game, work for a parked board lands on it, a review
/// finishing on a parked board reaches it, and Review on a finished bot game
/// copies it into the saved games once.
extension SelfCheck {
    static func pagesKeepTheirOwnBoards() {
        let state = AppState.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-pages-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        defer {
            state.turn(to: .analyse)
            state.present(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [], result: "*"))
            state.parkedBoards = [:]
            state.refreshSaved()
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
        }
        boardsStayApart(state)
        parkedReviewsFinish(state)
        reviewCopiesOnce(state)
        playedBotGameReviewsWithItsMoves(state)
        botGameComesBackAfterQuitting(state)
        check(Page.analyse.games == .saved && Page.play.games == .bots && Page.local.games == .local
              && Page.puzzles.games == nil && Page.settings.games == nil, "each game page lists its own games")
    }

    private static func boardsStayApart(_ state: AppState) {
        state.turn(to: .analyse)
        state.tags = ["Event": "Analysed"]
        state.flipped = true
        state.turn(to: .play)
        check(state.tags.isEmpty && !state.flipped && state.boardIsBackdrop, "Play has its own board, empty")
        state.onBoard(.analyse) { state.tags["Seen"] = "yes" }
        check(state.tags.isEmpty, "work for a parked board leaves the shown one alone")
        state.turn(to: .analyse)
        check(state.tags["Event"] == "Analysed" && state.tags["Seen"] == "yes" && state.flipped,
              "Analyse's board comes back as it was left, with the work done on it")
    }

    private static func parkedReviewsFinish(_ state: AppState) {
        state.review = ReviewState(id: 4242)
        state.turn(to: .play)
        let json = #"{"review":4242,"accuracy":{"w":90,"b":80},"counts":{}}"#
        guard let done = try? JSONDecoder().decode(ReviewDone.self, from: Data(json.utf8)) else { return check(false, "a review summary decodes") }
        state.received(done)
        check(state.review.summary == nil, "a parked board's review result doesn't land on the shown board")
        state.turn(to: .analyse)
        check(state.review.summary?.review == 4242, "a review finishing while its board is parked reaches that board")
        state.review = ReviewState()
    }

    private static func reviewCopiesOnce(_ state: AppState) {
        let game = SavedGame(startFen: AppState.startFen, entries: [], current: GameTree.root, tags: ["Date": "2026.12.07"],
                             result: "1-0", flipped: false, review: nil, analyses: nil, thinkTimes: nil)
        guard let source = try? state.store.save(game, title: "Won vs Club", moves: 0, id: nil, kind: .bot) else {
            return check(false, "a bot game is kept")
        }
        state.refreshSaved()
        guard let row = state.botGames.first(where: { $0.id == source }) else { return check(false, "the bot game lists") }
        state.openBotGame(row)
        check(state.page == .play && state.historyID == source && !state.boardIsBackdrop, "a bot game opens on Play")
        state.reviewInGames()
        let copy = state.savedID
        check(state.page == .analyse && copy != nil && copy != source, "Review opens a saved copy on Analyse")
        state.turn(to: .play)
        state.reviewInGames()
        let copies = state.savedGames.filter { $0.title == "Won vs Club · 2026.12.07" }.count
        check(state.savedID == copy && copies == 1, "Review again lands on the same copy: \(copies) copies")
        check(state.botGames.contains { $0.id == source }, "the bot game stays on Play's list")
    }

    /// A bot game played and resigned here, then Review: Analyse shows its moves.
    private static func playedBotGameReviewsWithItsMoves(_ state: AppState) {
        guard state.client.start() || state.engineName != nil,
              let e4 = engine(state, "play", ["fen": AppState.startFen, "uci": "e2e4"]) else {
            return check(false, "chess-engine plays e2e4 for the bot game")
        }
        let rookie = BotLevel(id: "rookie", name: "Rookie", rating: 600, blurb: "")
        state.turn(to: .play)
        state.beginMatch(Match(opponent: .bot(rookie), youPlayWhite: true, clock: MatchClock(minutes: 1, increment: 0),
                               colourChoice: .white), tags: ["White": "Me", "Black": "Rookie", "Event": AppState.botEvent])
        state.commitMatchMove(e4, after: GameTree.root)
        _ = spin(until: { state.board(of: .play).tree.mainline.count >= 2 }, seconds: 10)
        let played = state.board(of: .play).tree.mainline.count
        state.resign()
        state.reviewInGames()
        check(state.page == .analyse && played >= 1 && state.tree.mainline.count == played,
              "Review shows the bot game's \(played) moves on Analyse: \(state.tree.mainline.count)")
        _ = spin(until: { false }, seconds: 1.5)
        check(state.tree.mainline.count == played, "and they stay there: \(state.tree.mainline.count)")
    }

    /// (1-minute games: the bot's think time scales with the clock, so it answers within a second.)
    /// A bot game is on Play's list from its first move. Coming back after a
    /// quit with your clock run out while away loses on time; the bot turns
    /// down a draw when the position isn't level.
    private static func botGameComesBackAfterQuitting(_ state: AppState) {
        guard stockfishRuns(state) else { return print("skipped: a bot game needs Stockfish to move") }
        guard let e4 = engine(state, "play", ["fen": AppState.startFen, "uci": "e2e4"]) else {
            return check(false, "chess-engine plays e2e4")
        }
        let rookie = BotLevel(id: "rookie", name: "Rookie", rating: 600, blurb: "")
        state.turn(to: .play)
        state.beginMatch(Match(opponent: .bot(rookie), youPlayWhite: true, clock: MatchClock(minutes: 1, increment: 0),
                               colourChoice: .white), tags: ["White": "Me", "Black": "Rookie", "Event": AppState.botEvent])
        state.saveBotGame()
        state.offerDrawToBot()
        check(spin(until: { state.notice?.contains("declines") == true }, seconds: 10) && state.match?.isRunning == true,
              "the bot turns down a draw at the start: \(state.notice ?? "no answer")")
        state.commitMatchMove(e4, after: GameTree.root)
        guard spin(until: { state.board(of: .play).tree.mainline.count == 2 }, seconds: 10), let id = state.historyID,
              let row = state.botGames.first(where: { $0.id == id }) else {
            return check(false, "the bot answers and the game is on Play's list")
        }
        check(row.result == "*" && row.moves == 2, "a bot game is kept as it's played: \(row.result) \(row.moves)")
        // Your move, then the app is away for an hour.
        state.match?.turnStarted = Date().addingTimeInterval(-3600)
        state.saveBotGame()
        state.present(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [], result: "*"))
        state.refreshSaved()
        guard let kept = state.botGames.first(where: { $0.id == id }) else { return check(false, "the unfinished game is listed") }
        state.openBotGame(kept)
        check(state.tree.mainline.count == 2, "opening it puts the game back: \(state.tree.mainline.count) moves")
        check(spin(until: { state.match?.outcome != nil }, seconds: 3) && state.match?.outcome?.summary.contains("on time") == true,
              "your clock ran on while the app was away: \(state.match?.outcome?.summary ?? "still playing")")
    }

    /// Stockfish is installed: the release's smoke test has none (users
    /// install it themselves), so checks that need the bot to move skip
    /// without it, as the Go engine tests do.
    private static func stockfishRuns(_ state: AppState) -> Bool {
        var answered: Bool?
        Task { answered = (try? await state.client.call("hello", as: Hello.self)) != nil }
        _ = spin(until: { answered != nil }, seconds: 10)
        return answered == true
    }
}
