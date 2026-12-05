import SwiftUI

/// Badges pinned to a square's top-right corner: the reviewed verdict on the
/// move just played, and at checkmate, the mated and the winning king.
struct BadgesLayer: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry

    private var size: CGFloat { geometry.square * 0.38 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let ply = state.lastMove, let verdict = state.verdict(for: state.current) {
                // Only a brilliant pops its badge and pulls out the BRILLIANT pill;
                // a mate's or a solved puzzle's celebration leaves the badge as it is.
                if let celebration = state.celebration, celebration.wash == .brilliant, celebration.to == ply.to {
                    CelebratedBadge(celebration: celebration, moveClass: verdict.class, size: size,
                                    direction: corner(ply.to).x < geometry.size / 2 ? 1 : -1)
                        .position(corner(ply.to))
                } else if state.hero == nil {
                    // Any other celebrated move's badge waits for the piece to land.
                    ClassBadge(moveClass: verdict.class, size: size)
                        .position(corner(ply.to))
                        .id("verdict-\(state.current)")
                }
            }
            if state.position?.status == "checkmate", let kings = kings {
                symbolBadge("number", color: Color(hex: 0xED5030)).position(corner(kings.mated))
                symbolBadge("trophy.fill", color: Color(hex: 0x5E00FF)).position(corner(kings.winner))
            }
        }
        .frame(width: geometry.size, height: geometry.size, alignment: .topLeading)
        .allowsHitTesting(false)
    }


    private var kings: (mated: Int, winner: Int)? {
        guard let position = state.position else { return nil }
        let board = placement(of: state.fen)
        let mated = position.whiteToMove ? "wK" : "bK"
        let winner = position.whiteToMove ? "bK" : "wK"
        guard let m = board.first(where: { $0.value == mated })?.key,
              let w = board.first(where: { $0.value == winner })?.key else { return nil }
        return (m, w)
    }

    private func corner(_ index: Int) -> CGPoint {
        let o = geometry.origin(index), sq = geometry.square
        return CGPoint(x: o.x + sq - size * 0.32, y: o.y + size * 0.32)
    }

    private func symbolBadge(_ symbol: String, color: Color) -> some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(color)
            .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).stroke(.white.opacity(0.9), lineWidth: max(1, size * 0.06)))
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: size * 0.08, y: size * 0.04)
    }
}

/// A brilliant move's badge: it pops when the piece lands (the site's
/// 1 → 1.12 → 1 overshoot) with the "BRILLIANT" label sliding out behind it.
private struct CelebratedBadge: View {
    let celebration: BrilliantCelebration
    let moveClass: MoveClass
    let size: CGFloat
    let direction: CGFloat
    private static let pop = 0.3

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(celebration.start) - BrilliantCelebration.touchdown
            if t >= 0 {
                ZStack {
                    BrilliantLabel(celebration: celebration, badgeSize: size, direction: direction)
                        .frame(width: 0, height: 0, alignment: direction > 0 ? .leading : .trailing)
                    ClassBadge(moveClass: moveClass, size: size).scaleEffect(scale(t))
                }
            }
        }
    }

    private func scale(_ t: TimeInterval) -> CGFloat {
        let p = min(t / Self.pop, 1)
        return p < 0.5 ? 0.4 + 0.72 * CGFloat(easeOutCubic(p * 2)) : 1.12 - 0.12 * CGFloat(easeOutCubic((p - 0.5) * 2))
    }
}
