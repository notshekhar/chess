import Foundation

/// A game open on both the window and the menu bar app: a review finished
/// on one (a redo on another engine) shows on the other too.
extension SelfCheck {
    static func aFinishedReviewReachesTheOtherBoard() {
        let window = AppState.shared, menu = AppState.menu
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-share-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        defer {
            for board in [window, menu] {
                board.turn(to: .analyse)
                board.present(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [], result: "*"))
                board.refreshSaved()
            }
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
        }
        guard window.client.start() || window.engineName != nil,
              let e4 = engine(window, "play", ["fen": AppState.startFen, "uci": "e2e4"]),
              let e5 = engine(window, "play", ["fen": e4.fen, "uci": "e7e5"]) else {
            return check(false, "chess-engine plays e4 e5")
        }
        window.turn(to: .analyse)
        window.present(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [e4, e5], result: "*"))
        guard let id = try? window.store.save(window.snapshot, title: "Shared game", moves: 2, id: nil) else {
            return check(false, "the game saves")
        }
        window.refreshSaved()
        guard let row = window.savedGames.first(where: { $0.id == id }) else { return check(false, "the game lists") }
        window.openSaved(row)
        menu.openSaved(row)

        let best = #"{"review":31337,"index":0,"class":"best","best":"e2e4","accuracy":100,"idea":{"text":"Best."}}"#
        let done = #"{"review":31337,"accuracy":{"w":100,"b":100},"counts":{}}"#
        guard let move = try? JSONDecoder().decode(ReviewMove.self, from: Data(best.utf8)),
              let summary = try? JSONDecoder().decode(ReviewDone.self, from: Data(done.utf8)) else {
            return check(false, "review results decode")
        }
        window.review = ReviewState(id: 31337, nodes: window.tree.mainline)
        window.received(move)
        window.received(summary)
        check(menu.review.summary?.review == 31337 && menu.review.verdicts[0]?.best == "e2e4",
              "the menu bar app shows the review the window just finished: \(menu.review.verdicts.count) verdicts")
        check(menu.snapshot.review?.summary?.review == 31337, "and saves that review, not its old one")
    }
}
