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

    /// A board with premoves made on it, in order: a king's two-square step
    /// brings its rook, a pawn reaching the last rank becomes a queen. A
    /// premove whose piece is gone (the bot took it) is skipped.
    static func apply(_ premoves: [Premove], to board: [Int: String], white: Bool) -> [Int: String] {
        var board = board
        for move in premoves {
            guard let code = board[move.from], code.hasPrefix(white ? "w" : "b") else { continue }
            board[move.from] = nil
            let lastRank = move.to / 8 == 0 || move.to / 8 == 7
            board[move.to] = code.last == "P" && lastRank ? String(code.prefix(1)) + "Q" : code
            if code.last == "K", abs(move.to % 8 - move.from % 8) == 2 {
                let rank = move.from / 8 * 8, kingside = move.to % 8 == 6
                let rookFrom = rank + (kingside ? 7 : 0), rookTo = rank + (kingside ? 5 : 3)
                if let rook = board[rookFrom] {
                    board[rookFrom] = nil
                    board[rookTo] = rook
                }
            }
        }
        return board
    }
}
