import Foundation

/// Everything needed to put a game back exactly as it was saved: every
/// variation, the move on the board, the orientation and the finished review.
struct SavedGame: Codable {
    /// One tree node; nodes are stored in creation order, so rebuilding them
    /// in that order keeps each node's mainline child first.
    struct Entry: Codable {
        let id: Int
        let parent: Int
        let ply: Ply
    }

    struct Review: Codable {
        let nodes: [Int]
        let evals: [Int: Score]
        let verdicts: [Int: ReviewMove]
        let summary: ReviewDone?
    }

    let startFen: String
    let entries: [Entry]
    let current: Int
    let tags: [String: String]
    let result: String
    let flipped: Bool
    let review: Review?
    /// Finished engine searches by FEN, so reopening doesn't search again.
    /// Optional: saves made before this was kept have none.
    let analyses: [String: Analysis]?
    /// Seconds spent on moves played on this board, by node id. Optional:
    /// older saves have none.
    let thinkTimes: [Int: Double]?
}

extension SavedGame {
    /// The same game with another review, for a review that finished in the background.
    func with(review: Review) -> SavedGame {
        SavedGame(startFen: startFen, entries: entries, current: current, tags: tags, result: result,
                  flipped: flipped, review: review, analyses: analyses, thinkTimes: thinkTimes)
    }
}

extension GameTree {
    /// The tree as saved entries, oldest first.
    var entries: [SavedGame.Entry] {
        nodes.values.compactMap { node in
            guard let ply = node.ply, let parent = node.parent else { return nil }
            return SavedGame.Entry(id: node.id, parent: parent, ply: ply)
        }
        .sorted { $0.id < $1.id }
    }

    /// Rebuilds a saved tree, returning it with a map from saved ids to new ones.
    static func rebuild(startFen: String, entries: [SavedGame.Entry]) -> (GameTree, [Int: Int]) {
        var tree = GameTree(startFen: startFen)
        var ids = [GameTree.root: GameTree.root]
        for entry in entries.sorted(by: { $0.id < $1.id }) {
            guard let parent = ids[entry.parent] else { continue }
            ids[entry.id] = tree.add(entry.ply, after: parent)
        }
        return (tree, ids)
    }
}

/// A saved game as the library lists it.
struct SavedGameRow: Identifiable, Equatable {
    let id: Int64
    let title: String
    let result: String
    let moves: Int
    /// When the game was first saved.
    let createdAt: Date
}
