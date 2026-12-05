import Foundation

/// A move queued while the bot thinks, played the moment it's your turn if
/// it's legal then.
struct Premove: Equatable {
    let from: Int
    let to: Int

    /// The UCI move to try; a pawn reaching the last rank becomes a queen.
    func uci(promoting: Bool) -> String {
        Square.name(from) + Square.name(to) + (promoting ? "q" : "")
    }

    /// Squares a piece could reach once the opponent has moved, so the
    /// board's pieces don't block anything: every square on its lines, a
    /// pawn's pushes and both captures, castling from the king's home square.
    /// Only squares your own pieces hold are left out.
    static func reach(from square: Int, on board: [Int: String]) -> [Int] {
        guard let code = board[square], let kind = code.last else { return [] }
        let white = code.hasPrefix("w")
        let file = square % 8, rank = square / 8
        var out: [Int] = []
        func add(_ df: Int, _ dr: Int) {
            let f = file + df, r = rank + dr
            guard (0..<8).contains(f), (0..<8).contains(r) else { return }
            out.append(r * 8 + f)
        }
        func ray(_ df: Int, _ dr: Int) {
            for step in 1..<8 { add(df * step, dr * step) }
        }
        switch kind {
        case "N":
            for (df, dr) in [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)] { add(df, dr) }
        case "B":
            for (df, dr) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] { ray(df, dr) }
        case "R":
            for (df, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] { ray(df, dr) }
        case "Q":
            for (df, dr) in [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, 0), (-1, 0), (0, 1), (0, -1)] { ray(df, dr) }
        case "K":
            for (df, dr) in [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, 0), (-1, 0), (0, 1), (0, -1)] { add(df, dr) }
            if file == 4, rank == (white ? 0 : 7) { add(2, 0); add(-2, 0) }
        case "P":
            let forward = white ? 1 : -1
            add(0, forward)
            if rank == (white ? 1 : 6) { add(0, 2 * forward) }
            add(1, forward)
            add(-1, forward)
        default:
            break
        }
        return out.filter { board[$0]?.hasPrefix(white ? "w" : "b") != true }
    }
}
