import Foundation

/// Everything needed to put a game back exactly as it was saved: every
/// variation, the move on the board, the orientation and the finished review.
struct SavedGame: Codable {
    /// One tree node; entries list parents before children, children in
    /// order, so rebuilding them in that order keeps each mainline move first.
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
        /// Which rating rules made the verdicts (nil: before they were
        /// numbered). A review under older rules is redone on opening.
        var rules: Int? = nil

        /// 2: Chess.com's rules: win-% bands, Book, Miss, and Brilliant as
        /// the engine's own move offering material anywhere (2026-12-06).
        /// 3: Forced and the stricter Blunder. 4: book moves keep their
        /// grade and carry their opening's name.
        static let currentRules = 4

        var isCurrent: Bool { rules == Self.currentRules }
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
    /// The link of a game still being played, so reopening it follows it
    /// again until it ends. Optional: older saves and finished games have none.
    var liveLink: String? = nil
    /// GameTree.gameEnd, by saved node id. Optional: most games have none.
    var gameEnd: Int? = nil
    /// A game against a person on this network: who, your colour, the clocks.
    var local: LocalGameRecord? = nil
    /// A bot game still being played: the bot, your colour, the clocks.
    var bot: BotGameRecord? = nil
}

extension SavedGame {
    /// The game brought up to date with the site, for a live game synced
    /// while it isn't on the board; nil if nothing changed. A finished review
    /// covered fewer moves, so it loses its summary and runs again on opening.
    func adopting(_ game: LoadedGame, stillLive: Bool) -> (game: SavedGame, newMoves: Int)? {
        var (tree, _) = GameTree.rebuild(self)
        let before = tree.timedMainline
        tree.adoptGame(game.plies)
        guard tree.timedMainline != before || !stillLive else { return nil }
        let added = max(0, tree.mainline.count - before.count)
        let kept = review.map { Review(nodes: $0.nodes, evals: $0.evals, verdicts: $0.verdicts, summary: added > 0 ? nil : $0.summary, rules: $0.rules) }
        let updated = SavedGame(startFen: startFen, entries: tree.entries, current: current, tags: game.tags,
                                result: stillLive ? "*" : game.result, flipped: flipped, review: kept, analyses: analyses,
                                thinkTimes: thinkTimes, liveLink: stillLive ? liveLink : nil, gameEnd: tree.gameEnd, local: local, bot: bot)
        return (updated, added)
    }

    /// The same game with another review, for a review that finished in the background.
    func with(review: Review) -> SavedGame {
        SavedGame(startFen: startFen, entries: entries, current: current, tags: tags, result: result,
                  flipped: flipped, review: review, analyses: analyses, thinkTimes: thinkTimes, liveLink: liveLink, gameEnd: gameEnd, local: local, bot: bot)
    }
}

extension GameTree {
    /// The mainline's moves and clocks, to tell whether a sync changed anything.
    var timedMainline: [String] {
        mainline.map { "\(self[$0].ply?.uci ?? "")@\(self[$0].ply?.clock ?? -1)" }
    }

    /// The tree as saved entries, each parent before its children and
    /// children in order, so a mainline move added after a variation (a
    /// live game's) stays first. Older saves listed them by id, which is
    /// such an order too.
    var entries: [SavedGame.Entry] {
        var out: [SavedGame.Entry] = []
        var stack = [Self.root]
        while let id = stack.popLast() {
            let node = self[id]
            if let ply = node.ply, let parent = node.parent { out.append(SavedGame.Entry(id: id, parent: parent, ply: ply)) }
            stack += node.children.reversed()
        }
        return out
    }

    /// A saved game's tree, with where the game ends, and the map from saved ids to new ones.
    static func rebuild(_ saved: SavedGame) -> (GameTree, [Int: Int]) {
        var (tree, ids) = rebuild(startFen: saved.startFen, entries: saved.entries)
        // Saves from before games marked their end: a finished one ends on its last move.
        tree.gameEnd = saved.gameEnd.flatMap { ids[$0] } ?? (saved.result == "*" ? nil : tree.mainline.last)
        return (tree, ids)
    }

    /// Rebuilds a saved tree with its saved ids, returning it with a map from
    /// saved ids to the tree's (the same ids; entries whose parent is missing are dropped).
    static func rebuild(startFen: String, entries: [SavedGame.Entry]) -> (GameTree, [Int: Int]) {
        var tree = GameTree(startFen: startFen)
        var ids = [GameTree.root: GameTree.root]
        for entry in entries where ids[entry.parent] != nil {
            tree.restore(entry.ply, id: entry.id, after: entry.parent)
            ids[entry.id] = entry.id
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
    /// Still being played when last saved: it follows on again when opened.
    var isLive = false
}
