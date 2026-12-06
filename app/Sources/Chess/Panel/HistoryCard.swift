import SwiftUI

/// A finished bot or local game opened from its page's list: who it was
/// against and how it went, Review (a copy of it on Analyse), and the way to
/// a new game.
struct HistoryCard: View {
    @Environment(AppState.self) private var state
    let kind: GameStore.Kind

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PersonAvatar(name: opponent, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row?.title ?? "vs \(opponent)").font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Text(detail).font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.dim).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Button { state.reviewInGames() } label: { Label("Review", systemImage: "magnifyingglass").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(prominent: true))
                    .help("Opens it in your saved games on Analyse, reviewed")
                newGame
            }
        }
        .card(padding: 12)
    }

    @ViewBuilder private var newGame: some View {
        if kind == .bot {
            Button { state.openBotPicker() } label: { Label("New game", systemImage: "plus").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle())
        } else {
            Button { state.closeLocalGame() } label: { Label("People", systemImage: "wifi").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle())
        }
    }

    private var row: SavedGameRow? {
        (kind == .bot ? state.botGames : state.localGames).first { $0.id == state.historyID }
    }

    /// The side that wasn't you: the board is turned to your side when the game is kept.
    private var opponent: String { state.flipped ? state.whiteName : state.blackName }

    private var detail: String {
        [state.tags["Date"], state.tags["TimeControl"].map { $0 == "-" ? "No clock" : $0 }, state.result]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
