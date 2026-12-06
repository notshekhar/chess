import SwiftUI

/// The puzzles tab: your rating, what to do now, the puzzle on the board,
/// and its buttons. Opening the tab starts puzzles on this app's board.
struct MenuPuzzlesTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 10) {
            rating
            PuzzleStatus(session: state.puzzle)
            BoardView(size: MenuApp.boardSize)
            PuzzleActions()
        }
        .onAppear { if state.page != .puzzles { state.openPuzzles() } }
    }

    private var rating: some View {
        let progress = state.puzzleProgress
        return HStack(spacing: 12) {
            Text(String(progress.rating))
                .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.text)
                .contentTransition(.numericText())
            Text("RATING").font(Theme.caps(9.5)).tracking(0.8).foregroundStyle(Theme.faint)
            Spacer(minLength: 0)
            Label(String(progress.streak), systemImage: "flame.fill")
                .font(Theme.ui(12, .semibold).monospacedDigit()).foregroundStyle(Color(hex: 0xFF9F43))
            Label(String(progress.solved), systemImage: "checkmark.seal.fill")
                .font(Theme.ui(12, .semibold).monospacedDigit()).foregroundStyle(Theme.good)
            Button { state.dailyPuzzle() } label: { Image(systemName: "calendar") }
                .buttonStyle(IconButtonStyle()).help("Today's puzzle")
        }
        .frame(height: 26)
        .animation(Theme.snap, value: progress.rating)
    }
}
