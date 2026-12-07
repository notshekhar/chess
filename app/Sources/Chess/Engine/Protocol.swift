import Foundation

// The JSON shapes chess-engine speaks (see internal/server in the Go module).

/// One move as the board shows it.
struct Ply: Codable, Equatable {
    let san: String
    let uci: String
    let fen: String
    let check: Bool
    let mate: Bool
    let clock: Int

    var from: Int { Square.index(String(uci.prefix(2))) }
    var to: Int { Square.index(String(uci.dropFirst(2).prefix(2))) }
}

struct LoadedGame: Codable {
    let tags: [String: String]
    let startFen: String
    let plies: [Ply]
    let result: String
}

/// What the board needs to accept moves in a position.
struct PositionInfo: Codable, Equatable {
    let fen: String
    let turn: String
    let legal: [String]
    let check: Bool
    let status: String
    /// The idea of the move just played: what the side that moved now attacks.
    let threat: Threat?

    struct Threat: Codable, Equatable {
        let from: String
        let to: String
    }

    var whiteToMove: Bool { turn == "w" }
    var isOver: Bool { !status.isEmpty }

    func targets(from square: Int) -> [Int] {
        legal.filter { Square.index(String($0.prefix(2))) == square }
            .map { Square.index(String($0.dropFirst(2).prefix(2))) }
    }

    func isPromotion(from: Int, to: Int) -> Bool {
        legal.contains { $0.count == 5 && $0.hasPrefix(Square.name(from) + Square.name(to)) }
    }
}

struct Hello: Codable {
    let engine: String
    let version: String
}

/// A score from White's point of view; `mate` is the signed distance to mate.
struct Score: Codable, Equatable {
    let cp: Int
    let mate: Int

    static let even = Score(cp: 0, mate: 0)

    /// "+0.3", "-1.2", "#3", "#-2" like the site's eval chips.
    var label: String {
        if mate != 0 { return mate > 0 ? "#\(mate)" : "#-\(-mate)" }
        if cp == 32000 { return "1-0" }
        if cp == -32000 { return "0-1" }
        let pawns = Double(cp) / 100
        return (pawns >= 0 ? "+" : "") + String(format: abs(pawns) >= 10 ? "%.0f" : "%.1f", pawns)
    }

    /// A forced mate, or a game already over by checkmate (cp ±32000).
    var isDecided: Bool { mate != 0 || abs(cp) >= Self.mateScore - Self.mateHorizon }

    /// Stockfish's mate score, as chess-engine passes it on; a mate in n is that less n.
    private static let mateScore = 32000
    /// The longest mate a cp score can stand for.
    private static let mateHorizon = 1000

    /// The eval bar's fill for White on 0...1: a decided game fills the bar
    /// completely, anything else keeps a sliver of each side, like the site.
    var barShare: Double {
        if isDecided { return whiteShare > 0.5 ? 1 : 0 }
        return min(0.98, max(0.02, whiteShare))
    }

    /// White's chance of winning on 0...1 (Lichess' curve, as the review uses).
    var whiteShare: Double {
        let c = Double(max(-3000, min(3000, cp)))
        return 1 / (1 + exp(-0.00368208 * c))
    }
}

struct LiveLine: Codable, Equatable {
    let rank: Int
    let cp: Int
    let mate: Int
    let pv: [String]
    let san: [String]

    var score: Score { Score(cp: cp, mate: mate) }
}

struct Analysis: Codable, Equatable {
    let fen: String
    let depth: Int
    let nodes: Int
    let nps: Int
    let done: Bool
    let lines: [LiveLine]
    /// The engine that searched (EnginePicks ids); nil in games saved before there was a choice.
    var engine: String?

    /// Searches from before there was a choice ran on the installed Stockfish.
    var engineID: String { engine ?? EnginePicks.installed }
}

/// A move's verdict from the review, in descending order of quality.
enum MoveClass: String, Codable, CaseIterable {
    case brilliant, great, best, excellent, good, book, forced, inaccuracy, mistake, miss, blunder
}

struct ReviewPosition: Codable {
    let review: Int
    let index: Int
    let eval: Score
    let best: String?
}

struct ReviewMove: Codable {
    let review: Int
    let index: Int
    private(set) var `class`: MoveClass
    let best: String?
    let accuracy: Double
    private(set) var idea: Idea
    /// The opening theory the move is still in, e.g. "Petrov's Defense (C42)".
    let opening: String?

    /// This verdict as shown: a move still in theory reads as Book, naming
    /// its opening, when book moves are turned on; otherwise by its grade.
    func shown(book: Bool) -> ReviewMove {
        guard book, let opening else { return self }
        var copy = self
        copy.class = .book
        copy.idea = Idea(text: "Opening theory: \(opening).", better: nil, betterSan: nil, line: nil)
        return copy
    }
}

/// One sentence on what a move does, or for a mistake what goes wrong and
/// what was better (internal/review/ideas.go).
struct Idea: Codable, Equatable {
    let text: String
    let better: String?
    let betterSan: String?
    let line: [String]?
}

struct ReviewDone: Codable {
    struct Sides: Codable { let w: Double; let b: Double }
    /// Each side's game rating; 0 when it played too few moves to tell.
    struct Ratings: Codable { let w: Int; let b: Int }
    let review: Int
    let accuracy: Sides
    let counts: [String: [String: Int]]
    /// Missing from reviews saved before game ratings existed.
    let rating: Ratings?
}

struct ReviewStarted: Codable { let review: Int }

/// A game from chess.com's public archive (internal/chesscom in Go).
/// A game from a link: its PGN so far and whether it's still being played.
struct FetchedGame: Codable {
    let pgn: String
    let live: Bool
    let white: String
    let black: String
    /// When the last move was played (unix ms), if the site says; else 0.
    let lastMoveAt: Int64

    var lastMoveDate: Date? { lastMoveAt > 0 ? Date(timeIntervalSince1970: Double(lastMoveAt) / 1000) : nil }
}

/// A game in a player's list, on chess.com or Lichess (chess-engine gives both this shape).
struct ChessComGame: Codable, Identifiable {
    struct Player: Codable {
        let username: String
        let rating: Int
        let result: String
    }
    let url: String
    let pgn: String
    let time_class: String
    let end_time: Int
    let white: Player
    let black: Player

    var id: String { url }
    var ended: Date { Date(timeIntervalSince1970: TimeInterval(end_time)) }
}

struct ChessComMonth: Codable {
    let label: String
    let games: [ChessComGame]
    let hasMore: Bool
}

/// Squares as 0...63 with a1 = 0, matching the Go side.
enum Square {
    static func index(_ name: String) -> Int {
        let chars = Array(name.utf8)
        guard chars.count == 2 else { return -1 }
        return Int(chars[1] - 49) * 8 + Int(chars[0] - 97)
    }

    static func name(_ index: Int) -> String {
        let file = Character(UnicodeScalar(UInt8(97 + index % 8)))
        return "\(file)\(index / 8 + 1)"
    }
}
