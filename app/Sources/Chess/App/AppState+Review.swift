import SwiftUI

/// The background review of the loaded game: an evaluation per position and
/// a verdict per move, streamed in as chess-engine finds them.
struct ReviewState {
    var id: Int?
    /// Results from reviews numbered this or lower belong to a replaced game.
    var staleBelow = 0
    /// The mainline node ids reviewed, so results map back to nodes.
    var nodes: [Int] = []
    var evals: [Int: Score] = [:]       // position index (0 = start) → eval
    var verdicts: [Int: ReviewMove] = [:] // move index (0 = first move) → verdict
    var summary: ReviewDone?
    var failed = false

    var isRunning: Bool { id != nil && summary == nil && !failed }
    var progress: Double { nodes.isEmpty ? 0 : Double(verdicts.count) / Double(nodes.count) }
}

extension AppState {
    func startReview() {
        let ids = tree.mainline
        client.fire("cancelReview")
        review = ReviewState(staleBelow: max(review.id ?? 0, review.staleBelow), nodes: ids)
        guard !ids.isEmpty, engineName != nil else { return }
        let moves = ids.compactMap { tree[$0].ply?.uci }
        let start = tree[GameTree.root].fen
        Task {
            if let started = try? await client.call("review", ["startFen": start, "moves": moves], as: ReviewStarted.self) {
                review.id = started.review
            }
        }
    }

    /// The verdict on the move that led to node id, if the review reached it.
    func verdict(for id: Int) -> ReviewMove? {
        guard let index = review.nodes.firstIndex(of: id) else { return nil }
        return review.verdicts[index]
    }

    func reviewEval(at id: Int) -> Score? {
        if id == GameTree.root { return review.evals[0] }
        guard let index = review.nodes.firstIndex(of: id) else { return nil }
        return review.evals[index + 1]
    }

    /// Events can arrive before the review's id does; only drop ones for an older review.
    private func isCurrent(_ id: Int) -> Bool {
        id > review.staleBelow && (review.id == nil || review.id == id)
    }

    func received(_ p: ReviewPosition) {
        guard isCurrent(p.review) else { return }
        review.id = p.review
        review.evals[p.index] = p.eval
    }

    func received(_ m: ReviewMove) {
        guard isCurrent(m.review) else { return }
        review.verdicts[m.index] = m
    }

    func received(_ d: ReviewDone) {
        guard isCurrent(d.review) else { return }
        review.summary = d
        updateBotHistory()
    }
}
