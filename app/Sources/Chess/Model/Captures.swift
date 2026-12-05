import Foundation

/// Who has taken what, read from a position's pieces: each side's missing
/// pieces against the starting set, as chess.com shows under the players.
struct Captures: Equatable {
    /// Codes of the pieces White has taken ("bP", "bN", …), pawns first.
    let byWhite: [String]
    let byBlack: [String]
    /// White's material lead in pawns (negative when Black leads).
    let whiteLead: Int

    private static let order = ["P", "N", "B", "R", "Q"]
    private static let start = ["P": 8, "N": 2, "B": 2, "R": 2, "Q": 1]
    private static let value = ["P": 1, "N": 3, "B": 3, "R": 5, "Q": 9]

    init(fen: String) {
        let pieces = Array(placement(of: fen).values)
        func count(_ code: String) -> Int { pieces.filter { $0 == code }.count }
        byWhite = Self.missing("b", count)
        byBlack = Self.missing("w", count)
        whiteLead = Self.order.reduce(0) { sum, kind in
            sum + (count("w" + kind) - count("b" + kind)) * Self.value[kind]!
        }
    }

    /// A side's lost pieces. A promoted pawn shows up as an extra queen (or
    /// knight…), not a capture, so extras are taken off the missing pawns.
    private static func missing(_ color: String, _ count: (String) -> Int) -> [String] {
        let promoted = order.dropFirst().reduce(0) { $0 + max(0, count(color + $1) - start[$1]!) }
        return order.flatMap { kind -> [String] in
            let lost = kind == "P" ? 8 - count(color + "P") - promoted : start[kind]! - count(color + kind)
            return Array(repeating: color + kind, count: max(0, lost))
        }
    }
}
