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

    /// The line through id: its path, continued by first children to the end.
    func line(through id: Int) -> [Int] {
        var out = path(to: id)
        var cursor = id
        while let next = nodes[cursor]?.children.first {
            out.append(next)
            cursor = next
        }
        return out
    }

    /// The root's line of first children: the game as loaded.
    var mainline: [Int] { line(through: Self.root) }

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
