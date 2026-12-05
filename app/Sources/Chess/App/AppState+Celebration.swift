import SwiftUI

/// Stepping onto a brilliant or great move plays it the way the site does:
/// the piece's flight (slam or spin), and for a brilliant the board's dim,
/// teal wave and label. The board itself stays still (the site jolts it; we don't).
extension AppState {
    /// The flight for stepping from node `from` onto `to`, if that move is
    /// one the review celebrated. `next` holds the pieces after the move.
    func heroMove(from: Int, to: Int, pieces next: PieceTracker) -> HeroMove? {
        guard tree[to].parent == from, let ply = tree[to].ply, let verdict = verdict(for: to),
              let piece = next.pieces.first(where: { $0.square == ply.to }) else { return nil }
        let style: HeroMove.Style
        switch verdict.class {
        case .brilliant: style = .slam
        case .great: style = .spin
        default: return nil
        }
        return HeroMove(pieceID: piece.id, from: ply.from, to: ply.to, style: style, start: Date())
    }

    /// Runs a flight; a slam also runs the brilliant celebration around it.
    /// Each clears itself unless the board has moved on.
    func celebrate(_ move: HeroMove) {
        hero = move
        let party = move.style == .slam ? BrilliantCelebration(from: move.from, to: move.to, start: move.start) : nil
        celebration = party
        Task {
            try? await Task.sleep(for: .seconds(move.duration))
            if hero == move { hero = nil }
            guard let party else { return }
            try? await Task.sleep(for: .seconds(BrilliantCelebration.length - move.duration))
            if celebration == party { celebration = nil }
        }
    }
}
