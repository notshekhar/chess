import SwiftUI

/// Under the board and the moves: start, back, forward and end, flip, open
/// in the window, and Save while the game isn't saved yet.
struct MenuMoveControls: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                navButton("backward.end.fill") { state.first() }
                navButton("chevron.left") { state.back() }
                navButton("chevron.right") { state.forward() }
                navButton("forward.end.fill") { state.last() }
            }
            .padding(3)
            .background(Capsule().fill(Theme.card))
            Button { state.flip() } label: { Image(systemName: "arrow.up.arrow.down") }
                .buttonStyle(RoundButtonStyle(size: 30)).help("Flip the board")
            Button { state.openInWindow() } label: { Image(systemName: "macwindow.badge.plus") }
                .buttonStyle(RoundButtonStyle(size: 30)).help("Open this game in the Chess window")
            Spacer()
            if state.shownGame == nil {
                Button { state.saveGame(named: state.suggestedTitle) } label: { Label("Save", systemImage: "bookmark.fill") }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(FlatButtonStyle(prominent: true))
                    .help("Save this game; from then on it saves itself")
            }
        }
    }

    private func navButton(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(RoundButtonStyle(size: 28))
    }
}
