import SwiftUI

/// The moves tab: the game's moves with their variations, to jump straight
/// to any of them, beside a small board showing where you are.
struct MenuMovesTab: View {
    @Environment(AppState.self) private var state
    private static let boardSize: CGFloat = 168

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                BoardView(size: Self.boardSize)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                summary
            }
            MovesCard()
            MenuMoveControls()
        }
        .onAppear(perform: state.leavePuzzlesForAnalysis)
    }

    /// The game, the score here, and the move you're on.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.boardTitle).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(2)
            Text(state.shownLines.lines.first?.score.label ?? "…")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.chipText)
                .frame(width: 46, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.chip))
            if let ply = state.lastMove {
                Text("\(moveNumber) \(ply.san)").font(Theme.ui(12, .medium).monospacedDigit()).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 0)
            // In the board's order: the side at the top first.
            clock(white: state.flipped)
            clock(white: !state.flipped)
        }
        .frame(maxWidth: .infinity, maxHeight: Self.boardSize, alignment: .topLeading)
    }

    private func clock(white: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(white ? Color(hex: 0xf4f4f4) : Color(hex: 0x3d354f))
                .overlay(Circle().stroke(Color(hex: 0x7a6f92), lineWidth: white ? 0 : 1))
                .frame(width: 9, height: 9)
            ClockFace(white: white, compact: true)
        }
        .help(white ? state.whiteName : state.blackName)
    }

    /// "12." for white's move, "12…" for black's.
    private var moveNumber: String {
        let ply = state.tree.line(through: state.current).count
        return "\((ply + 1) / 2)\(ply % 2 == 1 ? "." : "…")"
    }
}
