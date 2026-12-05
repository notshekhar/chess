import Foundation

/// Premoves in a bot game: while the bot thinks you can pick up your own
/// piece and drop it where it could go; the move waits, tinted on the board,
/// and is played the moment the bot has moved, if it's legal then.
extension AppState {
    /// It's the bot's turn at the game's last move, so a move now is queued.
    var isPremoveTurn: Bool {
        guard let match, match.isRunning, current == match.tip, let position else { return false }
        return position.whiteToMove != match.youPlayWhite
    }

    /// Whether a piece on square is yours to premove.
    func canPremove(_ square: Int) -> Bool {
        guard isPremoveTurn, let match, let code = placement(of: fen)[square] else { return false }
        return code.hasPrefix(match.youPlayWhite ? "w" : "b")
    }

    func premoveTargets(from square: Int) -> [Int] {
        Premove.reach(from: square, on: placement(of: fen))
    }

    func queuePremove(from: Int, to: Int) {
        premove = Premove(from: from, to: to)
        selected = nil
    }

    func cancelPremove() { premove = nil }

    /// After the bot's move: plays the queued premove if the new position
    /// allows it, otherwise drops it. Moves are played from the board's
    /// position, so it waits for you to be looking at the game's last move.
    func playPremove(in position: PositionInfo) {
        guard let queued = premove else { return }
        premove = nil
        guard current == match?.tip else { return }
        let pawn = placement(of: position.fen)[queued.from]?.last == "P"
        let lastRank = queued.to / 8 == 0 || queued.to / 8 == 7
        let uci = queued.uci(promoting: pawn && lastRank)
        guard position.legal.contains(uci) else { return }
        play(uci, animated: true)
    }
}
