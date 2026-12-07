import SwiftUI

/// The background review of the loaded game: an evaluation per position and
/// a verdict per move, streamed in as chess-engine finds them.
struct ReviewState {
    /// The review the board asked for; only its results are taken.
    var id: Int?
    /// Tells this request apart from later ones, so a reply that comes back
    /// after the board moved on can cancel its review.
    var request = UUID()
    /// The mainline node ids reviewed, so results map back to nodes.
    var nodes: [Int] = []
    var evals: [Int: Score] = [:]       // position index (0 = start) → eval
    var verdicts: [Int: ReviewMove] = [:] // move index (0 = first move) → verdict
    var summary: ReviewDone?
    var failed = false

    var isRunning: Bool { id != nil && summary == nil && !failed }
    /// Asked for or running: not yet done.
    var isUnderway: Bool { !nodes.isEmpty && summary == nil && !failed }
    var progress: Double { nodes.isEmpty ? 0 : Double(verdicts.count) / Double(nodes.count) }
}

extension AppState {
    /// Reviews the game on the board, replacing its review so far. Reviews
    /// of other games keep running (AppState+BackgroundReviews).
    /// `keepingResults`: a game that only grew (a live one) keeps what's
    /// been found while the new review fills in the rest, so nothing blanks;
    /// chess-engine remembers its searches, so only the new moves cost time.
    func startReview(keepingResults: Bool = false) {
        let ids = tree.mainline
        if let id = review.id, review.isRunning { client.fire("cancelReview", ["review": id]) }
        let old = review
        review = ReviewState(nodes: ids)
        if keepingResults, ids.starts(with: old.nodes) {
            review.evals = old.evals
            review.verdicts = old.verdicts
        }
        guard !ids.isEmpty, engineName != nil else { return }
        let request = review.request
        let moves = ids.compactMap { tree[$0].ply?.uci }
        let params: [String: Any] = ["startFen": tree[GameTree.root].fen, "moves": moves, "timeControl": tags["TimeControl"] ?? "",
                                     "depth": depths.review, "engine": picks.review]
        let home = boardPage
        Task {
            let started = try? await client.call("review", params, as: ReviewStarted.self)
            onBoard(home) { adopt(started, for: request) }
        }
    }

    /// The review the board asked for gets its id; one asked for before a
    /// newer request is cancelled; one that didn't start says so instead of
    /// leaving the board waiting.
    private func adopt(_ started: ReviewStarted?, for request: UUID) {
        guard let started else {
            if review.request == request { review.failed = true }
            return
        }
        if review.request == request {
            review.id = started.review
        } else {
            client.fire("cancelReview", ["review": started.review])
        }
    }

    /// No review for the game on the board (one still being played, whose
    /// review would give the moves away).
    func dropReview() {
        if let id = review.id, review.isRunning { client.fire("cancelReview", ["review": id]) }
        review = ReviewState()
    }

    /// The verdict on the move that led to node id, if the review reached it.
    func verdict(for id: Int) -> ReviewMove? {
        guard let index = review.nodes.firstIndex(of: id) else { return nil }
        return review.verdicts[index]?.shown(book: showBookMoves)
    }

    /// Every verdict so far, as shown.
    var shownVerdicts: [ReviewMove] {
        review.verdicts.values.map { $0.shown(book: showBookMoves) }
    }

    /// How many of one side's moves landed in each tally bucket, as shown.
    func tally(white: Bool) -> [MoveClass: Int] {
        var counts: [MoveClass: Int] = [:]
        for (index, verdict) in review.verdicts where index < review.nodes.count {
            let node = review.nodes[index]
            guard tree.nodes[node] != nil, tree.isWhiteMove(node) == white else { continue }
            counts[MoveClassStyle.bucket(verdict.shown(book: showBookMoves).class), default: 0] += 1
        }
        return counts
    }

    /// Both boards show book moves the same way.
    func setShowBookMoves(_ on: Bool) {
        for board in AppState.boards { board.showBookMoves = on }
    }

    func reviewEval(at id: Int) -> Score? {
        if id == GameTree.root { return review.evals[0] }
        guard let index = review.nodes.firstIndex(of: id) else { return nil }
        return review.evals[index + 1]
    }

    // Each result goes to the board running that review (shown or parked on
    // its page) or to one running in the background; anything else belongs
    // to a review that was dropped.

    func received(_ p: ReviewPosition) {
        if receivedInBackground(p.review, { $0.evals[p.index] = p.eval }) { return }
        updateReview(p.review) { $0.evals[p.index] = p.eval }
    }

    func received(_ m: ReviewMove) {
        if receivedInBackground(m.review, { $0.verdicts[m.index] = m }) { return }
        // Kept as it goes, so a review cut short (the app quit, a live game
        // left) picks up where it was instead of starting over.
        if updateReview(m.review, { $0.verdicts[m.index] = m }) == boardPage { scheduleAutosave() }
    }

    func received(_ d: ReviewDone) {
        if backgroundReviews[d.review] != nil { return finishBackgroundReview(d.review, d) }
        guard let page = page(reviewing: d.review) else { return }
        onBoard(page) {
            review.summary = d
            saveShownGame()
            if let game = shownGame {
                shareFinishedReview(of: game.id, moves: review.nodes.compactMap { tree[$0].ply?.uci }, review)
            }
        }
    }

    /// Applies a result to the board running review `id`, without swapping a
    /// parked one in (a review sends hundreds). Returns that board's page.
    @discardableResult
    private func updateReview(_ id: Int, _ change: (inout ReviewState) -> Void) -> Page? {
        guard let page = page(reviewing: id) else { return nil }
        if page == boardPage { change(&review) } else { change(&parkedBoards[page, default: BoardSlot()].review) }
        return page
    }
}
