import Foundation

/// A review still running for a saved or bot game that's no longer on the
/// board. Its results keep coming in here, and when it's done they're written
/// into that game's row, so you can move between games while reviews run.
struct BackgroundReview {
    let gameID: Int64
    let kind: GameStore.Kind
    let title: String
    /// The mainline it reviews, to match it to the game when it's saved or reopened.
    let moves: [String]
    var state: ReviewState
}

extension AppState {
    /// A running review of a saved game carries on in the background; any
    /// other is cancelled. Call through leaveShownGame.
    func setReviewAside() {
        defer { review = ReviewState() }
        guard review.isRunning, let id = review.id else { return }
        guard let gameID = savedID ?? historyID, let title = savedTitle ?? botGames.first(where: { $0.id == gameID })?.title else {
            client.fire("cancelReview", ["review": id])
            return
        }
        backgroundReviews[id] = BackgroundReview(gameID: gameID, kind: historyID == nil ? .saved : .bot, title: title,
                                                 moves: review.nodes.compactMap { tree[$0].ply?.uci }, state: review)
    }

    /// Puts a game's background review back on the board when the game is
    /// opened again, if its moves still match. Returns whether it did.
    func resumeBackgroundReview(for gameID: Int64) -> Bool {
        guard let (id, parked) = backgroundReviews.first(where: { $0.value.gameID == gameID }) else { return false }
        let line = tree.mainline
        guard line.compactMap({ tree[$0].ply?.uci }) == parked.moves else { return false }
        backgroundReviews[id] = nil
        var resumed = parked.state
        resumed.nodes = line
        review = resumed
        return true
    }

    /// A deleted game's review has nothing to go into.
    func cancelBackgroundReview(of gameID: Int64) {
        for (id, parked) in backgroundReviews where parked.gameID == gameID {
            backgroundReviews[id] = nil
            client.fire("cancelReview", ["review": id])
        }
    }

    /// Routes a review event to a background review; false if it isn't one.
    func receivedInBackground(_ id: Int, _ update: (inout ReviewState) -> Void) -> Bool {
        guard backgroundReviews[id] != nil else { return false }
        update(&backgroundReviews[id]!.state)
        return true
    }

    /// A background review finished: its results go into its game's row.
    func finishBackgroundReview(_ id: Int, _ done: ReviewDone) {
        guard var parked = backgroundReviews.removeValue(forKey: id) else { return }
        parked.state.summary = done
        do {
            try saveReview(parked)
            refreshSaved()
        } catch {
            notice = "Couldn't keep the review of \(parked.title): \(error.localizedDescription)"
        }
    }

    /// Writes a review into a game's saved row, keyed by that row's own node
    /// ids. A game whose moves changed since is left alone.
    private func saveReview(_ parked: BackgroundReview) throws {
        let store = try store
        guard let saved = try store.load(parked.gameID) else { return }
        let (rebuilt, ids) = GameTree.rebuild(saved)
        guard rebuilt.mainline.compactMap({ rebuilt[$0].ply?.uci }) == parked.moves else { return }
        let savedIDs = Dictionary(uniqueKeysWithValues: ids.map { ($1, $0) })
        let review = SavedGame.Review(nodes: rebuilt.mainline.compactMap { savedIDs[$0] }, evals: parked.state.evals,
                                      verdicts: parked.state.verdicts, summary: parked.state.summary,
                                      rules: SavedGame.Review.currentRules)
        try store.save(saved.with(review: review), title: parked.title, moves: parked.moves.count, id: parked.gameID, kind: parked.kind)
    }

    /// How far a saved or bot game's review has got, on the board or in the
    /// background; nil when none is underway. For the games list.
    func reviewProgress(of gameID: Int64) -> Double? {
        if shownGame?.id == gameID {
            return review.isUnderway && engineName != nil ? review.progress : nil
        }
        return backgroundReviews.values.first { $0.gameID == gameID }?.state.progress
    }
}
