import Foundation

/// A piece on the board with an identity that survives moves, so SwiftUI can
/// slide it from square to square instead of redrawing the board.
struct BoardPiece: Identifiable, Equatable {
    let id: Int
    let code: String   // "wK", "bP", …
    var square: Int
}

/// Reads a FEN's piece placement into square → piece code.
func placement(of fen: String) -> [Int: String] {
    var out: [Int: String] = [:]
    let rows = fen.split(separator: " ").first?.split(separator: "/") ?? []
    for (row, text) in rows.enumerated() {
        var file = 0
        for ch in text {
            if let skip = ch.wholeNumberValue { file += skip; continue }
            let color = ch.isUppercase ? "w" : "b"
            out[(7 - row) * 8 + file] = color + ch.uppercased()
            file += 1
        }
    }
    return out
}

/// Carries piece identities from one position to the next: pieces that stay
/// keep their square, and each kind's leftovers pair up by nearest distance.
/// That covers single moves, castling, captures and long jumps through the
/// game alike; anything unpaired appears or disappears.
struct PieceTracker {
    private(set) var pieces: [BoardPiece] = []
    private var nextID = 0

    /// Moves to the new placement and returns the longest distance any piece slid.
    @discardableResult
    mutating func update(to target: [Int: String]) -> Int {
        var result: [BoardPiece] = []
        var longest = 0
        for code in Set(target.values).union(pieces.map(\.code)) {
            var old = pieces.filter { $0.code == code }
            var open = target.filter { $0.value == code }.map(\.key)
            for square in open where old.contains(where: { $0.square == square }) {
                result.append(old.first { $0.square == square }!)
                old.removeAll { $0.square == square }
                open.removeAll { $0 == square }
            }
            while !open.isEmpty, !old.isEmpty {
                let (i, j) = nearest(old.map(\.square), open)
                var piece = old.remove(at: i)
                longest = max(longest, distance(piece.square, open[j]))
                piece.square = open.remove(at: j)
                result.append(piece)
            }
            for square in open {
                result.append(BoardPiece(id: nextID, code: code, square: square))
                nextID += 1
            }
        }
        pieces = result.sorted { $0.id < $1.id }
        return longest
    }

    private func nearest(_ from: [Int], _ to: [Int]) -> (Int, Int) {
        var best = (0, 0, Int.max)
        for (i, a) in from.enumerated() {
            for (j, b) in to.enumerated() where distance(a, b) < best.2 {
                best = (i, j, distance(a, b))
            }
        }
        return (best.0, best.1)
    }
}

/// Chebyshev distance: how many king steps apart two squares are.
func distance(_ a: Int, _ b: Int) -> Int {
    max(abs(a % 8 - b % 8), abs(a / 8 - b / 8))
}
