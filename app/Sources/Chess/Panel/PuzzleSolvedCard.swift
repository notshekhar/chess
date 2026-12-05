import SwiftUI

/// Over the board once a puzzle is solved, after the green wave has run:
/// a tick that pops in, the rating change, and the way on to the next one.
struct PuzzleSolvedCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let session = state.puzzle, session.phase == .solved, !session.cardDismissed {
            SolvedCardBody(session: session, rating: state.puzzleProgress.rating)
                .id(session.puzzle.id)
        }
    }
}

private struct SolvedCardBody: View {
    @Environment(AppState.self) private var state
    let session: PuzzleSession
    let rating: Int
    @State private var shown = false
    @State private var tickPopped = false

    /// The card waits for the wave to start spreading before it comes up.
    private static let delay = BrilliantCelebration.touchdown + 0.35

    var body: some View {
        VStack(spacing: 10) {
            tick
            Text(session.missed ? "Solved, with help" : "Solved!")
                .font(Theme.ui(20, .bold)).foregroundStyle(Theme.text)
            ratingLine
            HStack(spacing: 6) {
                Button { state.analysePuzzle() } label: { Label("Analyse", systemImage: "magnifyingglass") }
                    .buttonStyle(FlatButtonStyle())
                Button { state.nextPuzzle() } label: {
                    HStack(spacing: 6) {
                        Text("Next puzzle")
                        Image(systemName: "arrow.right")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle(prominent: true))
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 16)
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
        .overlay(alignment: .topTrailing) {
            Button { state.dismissSolvedCard() } label: { Image(systemName: "xmark") }
                .buttonStyle(IconButtonStyle()).help("Close, to look at the board")
                .padding(8)
        }
        .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        .scaleEffect(shown ? 1 : 0.92)
        .opacity(shown ? 1 : 0)
        .task {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78).delay(Self.delay)) { shown = true }
            // The tick overshoots and settles, like the brilliant badge.
            withAnimation(.spring(response: 0.32, dampingFraction: 0.45).delay(Self.delay + 0.12)) { tickPopped = true }
        }
    }

    private var tick: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 26, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 58, height: 58)
            .background(Circle().fill(Color(hex: 0x14B866)))
            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 3))
            .shadow(color: Color(hex: 0x14B866).opacity(0.6), radius: 14)
            .scaleEffect(tickPopped ? 1 : 0.4)
    }

    @ViewBuilder private var ratingLine: some View {
        HStack(spacing: 6) {
            Text("Rating \(String(rating))").foregroundStyle(Theme.dim)
            if let change = session.ratingChange, change != 0 {
                Text(change > 0 ? "+\(change)" : "\(change)").foregroundStyle(change > 0 ? Theme.good : Theme.fail)
            }
        }
        .font(Theme.ui(12.5, .semibold).monospacedDigit())
    }
}
