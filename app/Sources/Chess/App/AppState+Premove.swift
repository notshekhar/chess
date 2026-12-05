import SwiftUI

/// Premoves in a bot game, as on chess.com: while the bot thinks you can
/// move your pieces ahead, one premove after another. Each is drawn where it
/// goes, tinted, and they're played in order, one each time it's your turn;
/// the first that isn't legal then drops the rest.
extension AppState {
    /// It's the bot's turn at the game's last move, so a move now is queued.
    var isPremoveTurn: Bool {
        guard let match, match.isRunning, current == match.tip, let position else { return false }
        return position.whiteToMove != match.youPlayWhite
    }

    /// The pieces as the board shows them at a node: at the game's last
    /// move, with your premoves already made.
    func shownPlacement(at id: Int) -> [Int: String] {
        let board = placement(of: tree[id].fen)
        guard !premoves.isEmpty, id == match?.tip, let match else { return board }
        return Premove.apply(premoves, to: board, white: match.youPlayWhite)
    }

    /// Whether a piece on square is yours to premove, wherever earlier premoves put it.
    func canPremove(_ square: Int) -> Bool {
        guard isPremoveTurn, let match, let code = shownPlacement(at: current)[square] else { return false }
        return code.hasPrefix(match.youPlayWhite ? "w" : "b")
    }

    /// Where a piece may be premoved: squares one bot move could make it
    /// legal on, judged on the board the earlier premoves leave.
    func premoveTargets(from square: Int) -> [Int] {
        guard let match else { return [] }
        let before = premoves.last.map { (from: $0.from, to: $0.to) } ?? lastMove.map { (from: $0.from, to: $0.to) }
        return PremoveRules(board: shownPlacement(at: current), white: match.youPlayWhite, lastMove: before).targets(from: square)
    }

    /// Queues a premove if the rules allow it; a drop anywhere else just lets go.
    func queuePremove(from: Int, to: Int, animated: Bool) {
        guard premoveTargets(from: from).contains(to) else {
            selected = nil
            return
        }
        premoves.append(Premove(from: from, to: to))
        selected = nil
        redrawPremoves(animated: animated)
    }

    func cancelPremove() {
        guard !premoves.isEmpty else { return }
        premoves = []
        redrawPremoves(animated: true)
    }

    /// When it's your turn: plays the next premove if the position allows
    /// it, otherwise drops them all. The rest wait for your next turn.
    func playPremove(in position: PositionInfo) {
        guard let next = premoves.first else { return }
        let pawn = placement(of: position.fen)[next.from]?.last == "P"
        let lastRank = next.to / 8 == 0 || next.to / 8 == 7
        let uci = next.uci(promoting: pawn && lastRank)
        guard current == match?.tip, position.legal.contains(uci) else { return cancelPremove() }
        premoves.removeFirst()
        play(uci, animated: true)
    }

    /// Moves the pieces to where the premoves put them (or back).
    private func redrawPremoves(animated: Bool) {
        var next = tracker
        let slide = Self.slide(longest: next.update(to: shownPlacement(at: current)))
        withAnimation(animated ? slide : nil) { tracker = next }
    }
}
