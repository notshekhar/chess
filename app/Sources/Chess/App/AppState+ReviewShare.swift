import Foundation

/// The window and the menu bar app each keep their own copy of a game they
/// have open. A review finished on one (a redo on another engine, say) is
/// handed to the other, so it neither shows the old verdicts nor saves them
/// back over the new ones.
extension AppState {
    /// A review of saved or bot game `gameID`, over mainline `moves`, just finished and was saved.
    func shareFinishedReview(of gameID: Int64, moves: [String], _ finished: ReviewState) {
        for board in Self.boards where board !== self {
            board.cancelBackgroundReview(of: gameID)
            for page in Self.boardPages where board.shows(gameID, on: page) {
                board.onBoard(page) { board.take(finished, over: moves) }
            }
        }
    }

    private func shows(_ gameID: Int64, on page: Page) -> Bool {
        let slot = board(of: page)
        return slot.savedID == gameID || slot.historyID == gameID
    }

    /// Takes another board's finished review, if this board's game has the
    /// same moves (one that grew since reviews the rest itself). Its own
    /// review of the game is dropped.
    private func take(_ finished: ReviewState, over moves: [String]) {
        let line = tree.mainline
        guard line.compactMap({ tree[$0].ply?.uci }) == moves else { return }
        if let id = review.id, review.isRunning { client.fire("cancelReview", ["review": id]) }
        review = ReviewState(nodes: line, evals: finished.evals, verdicts: finished.verdicts, summary: finished.summary)
    }
}
