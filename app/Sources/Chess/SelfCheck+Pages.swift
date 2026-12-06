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
}
