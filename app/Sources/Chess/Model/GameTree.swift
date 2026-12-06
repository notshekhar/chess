import Foundation

/// Every position reached in this analysis: the loaded game's mainline plus
/// the variations played on the board. A node's first child continues its
/// line; later children are variations.
struct GameTree {
    struct Node: Identifiable {
        let id: Int
        let parent: Int?
        let ply: Ply?        // nil only for the root
        let fen: String
        let depth: Int       // plies from the root
        var children: [Int] = []
    }

    static let root = 0
    private(set) var nodes: [Int: Node]
    private var nextID = 1
    /// Whether the root position has White to move (set-ups can start with Black).
    let whiteStarts: Bool
    /// The game's own last move, for a game played elsewhere (followed live):
    /// the mainline stops here, so moves tried on the board after it are
    /// variations, never the players' moves.
    var gameEnd: Int?

    init(startFen: String) {
        nodes = [Self.root: Node(id: Self.root, parent: nil, ply: nil, fen: startFen, depth: 0)]
        whiteStarts = startFen.split(separator: " ").dropFirst().first != "b"
    }

    subscript(id: Int) -> Node { nodes[id]! }

    /// The child reached by ply, reusing an existing one with the same move.
    mutating func add(_ ply: Ply, after parent: Int) -> Int {
        if let existing = nodes[parent]!.children.first(where: { nodes[$0]?.ply?.uci == ply.uci }) {
            return existing
        }
        let id = nextID
        nextID += 1
        nodes[id] = Node(id: id, parent: parent, ply: ply, fen: ply.fen, depth: nodes[parent]!.depth + 1)
        nodes[parent]!.children.append(id)
        return id
    }

    /// A move of the game itself: added (or found) after parent and made
    /// that node's first child, so whatever was tried there becomes a
    /// variation. A ply whose clock arrived late refreshes the node's.
    mutating func addMain(_ ply: Ply, after parent: Int) -> Int {
        let id = add(ply, after: parent)
        nodes[parent]!.children.removeAll { $0 == id }
        nodes[parent]!.children.insert(id, at: 0)
        let node = nodes[id]!
        if ply.clock >= 0, node.ply?.clock != ply.clock {
            nodes[id] = Node(id: id, parent: parent, ply: ply, fen: node.fen, depth: node.depth, children: node.children)
        }
        return id
    }

    /// Brings in a game played elsewhere: its moves become the mainline (any
    /// moves tried along the way turn into variations) and its last move the
    /// game's end. Returns that last move's node. A shorter copy of the game
    /// we already have is an older answer (sites cache, polls cross), never a
    /// takeback, so it changes nothing; moves that differ are a correction.
    @discardableResult
    mutating func adoptGame(_ plies: [Ply]) -> Int {
        let known = mainline
        if plies.count < known.count, zip(plies, known).allSatisfy({ $0.uci == self[$1].ply?.uci }) {
            return known.last ?? Self.root
        }
        var tip = Self.root
        for ply in plies { tip = addMain(ply, after: tip) }
        gameEnd = tip
        return tip
    }

    /// Puts back a saved node under its saved id, so ids kept beside the tree
    /// (the review, think times, where you were) still point at it.
    mutating func restore(_ ply: Ply, id: Int, after parent: Int) {
        guard nodes[id] == nil, let depth = nodes[parent]?.depth else { return }
        nodes[id] = Node(id: id, parent: parent, ply: ply, fen: ply.fen, depth: depth + 1)
        nodes[parent]!.children.append(id)
        nextID = max(nextID, id + 1)
    }

    /// Node ids from the root (excluded) down to id.
    func path(to id: Int) -> [Int] {
        var out: [Int] = []
        var cursor: Int? = id
        while let c = cursor, c != Self.root {
            out.append(c)
            cursor = nodes[c]?.parent
        }
        return out.reversed()
    }

    /// The line through id: its path, continued by first children to the
    /// end (or to the game's end, past which only variations go).
    func line(through id: Int) -> [Int] {
        var out = path(to: id)
        var cursor = id
        while cursor != gameEnd, let next = nodes[cursor]?.children.first {
            out.append(next)
            cursor = next
        }
        return out
    }

    /// The root's line of first children: the game as loaded.
    var mainline: [Int] { line(through: Self.root) }

    /// The game's own moves, in plies: up to its end, not lines tried past it.
    var gameLength: Int { gameEnd.flatMap { nodes[$0]?.depth } ?? mainline.count }

    func isWhiteMove(_ id: Int) -> Bool {
        (nodes[id]!.depth % 2 == 1) == whiteStarts
    }

    /// Whether White is to move after node `id`, from its FEN.
    func whiteToMove(_ id: Int) -> Bool {
        nodes[id]!.fen.split(separator: " ").dropFirst().first == "w"
    }

    /// "12." for White's twelfth move, "12…" for Black's.
    func moveNumber(_ id: Int) -> Int {
        let depth = nodes[id]!.depth + (whiteStarts ? 0 : 1)
        return (depth + 1) / 2
    }
}
