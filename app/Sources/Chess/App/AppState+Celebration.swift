import SwiftUI

/// Stepping onto a brilliant or great move plays it the way the site does:
/// the piece's flight (slam or glide), and for a brilliant the board's dim,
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
        case .great: style = .glide
        default: return nil
        }
        return HeroMove(pieceID: piece.id, from: ply.from, to: ply.to, style: style, start: Date())
    }

    /// A mating move: the brilliant effect in gold around it, with the
    /// CHECKMATE stamp (BoardStamp), and the brilliant chime and the
    /// trackpad's rumble as the wave starts — the same chime as a solved puzzle.
    func celebrateMate(_ ply: Ply) {
        let party = BrilliantCelebration(from: ply.from, to: ply.to, start: Date(), wash: .checkmate)
        run(party)
        chimeAtTouchdown(of: party)
        Haptics.rumble(after: BrilliantCelebration.touchdown)
    }

    /// The brilliant chime as a celebration's wave starts, unless the board moved on first.
    func chimeAtTouchdown(of party: BrilliantCelebration) {
        Task {
            try? await Task.sleep(for: .seconds(BrilliantCelebration.touchdown))
            if celebration == party, soundEnabled { sounds.play(.brilliant) }
        }
    }

    /// A game that ended without a mate on the board, around its last move
    /// `ply`: DRAW, RESIGNS or TIME (a mate is celebrated as it lands).
    func celebrateGameEnd(after ply: Ply) {
        guard !ply.mate, let wash = endingWash else { return }
        stampEnding(wash, after: ply, loserIsWhite: wash == .draw ? nil : result == "0-1")
    }

    /// The ending's effect, its stamp and the brilliant chime, so an ending
    /// watched live isn't missed. No rumble. A draw runs out from the last
    /// move; a side that resigned or flagged has it run out from its king,
    /// in its colour, so you see who it was.
    func stampEnding(_ wash: BrilliantCelebration.Wash, after ply: Ply, loserIsWhite: Bool? = nil) {
        let king = loserIsWhite.flatMap { white in placement(of: ply.fen).first { $0.value == (white ? "wK" : "bK") }?.key }
        var party = BrilliantCelebration(from: king ?? ply.from, to: king ?? ply.to, start: Date(), wash: wash)
        party.loserIsWhite = loserIsWhite
        run(party)
        chimeAtTouchdown(of: party)
    }

    /// How the game on the board ended, read from its result and Termination tag.
    private var endingWash: BrilliantCelebration.Wash? {
        switch result {
        case "1/2-1/2": return .draw
        case "1-0", "0-1": return tags["Termination"]?.lowercased().contains("time") == true ? .flagged : .resigned
        default: return nil
        }
    }

    /// Shows a board celebration and clears it when it's done, unless another replaced it.
    func run(_ party: BrilliantCelebration) {
        celebration = party
        Task {
            try? await Task.sleep(for: .seconds(BrilliantCelebration.length))
            if celebration == party { celebration = nil }
        }
    }

    /// Confetti over the board, starting after `delay` (to let a mate's stamp land first).
    func throwConfetti(after delay: TimeInterval) {
        let start = Date().addingTimeInterval(delay)
        confetti = start
        Task {
            try? await Task.sleep(for: .seconds(delay + Confetti.length))
            if confetti == start { confetti = nil }
        }
    }

    /// Runs a flight; a slam also runs the brilliant celebration around it.
    /// Each clears itself unless the board has moved on.
    func celebrate(_ move: HeroMove) {
        hero = move
        let party = switch move.style {
        case .slam: BrilliantCelebration(from: move.from, to: move.to, start: move.start)
        // Shifted so the short violet wave leaves the square as the glide lands.
        case .glide: BrilliantCelebration(from: move.from, to: move.to,
                                          start: move.start.addingTimeInterval(HeroMove.glideLanding - BrilliantCelebration.touchdown), wash: .great)
        }
        celebration = party
        Task {
            try? await Task.sleep(for: .seconds(move.duration))
            if hero == move { hero = nil }
                try? await Task.sleep(for: .seconds(BrilliantCelebration.length - move.duration))
            if celebration == party { celebration = nil }
        }
    }
}
