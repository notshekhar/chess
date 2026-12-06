import SwiftUI

/// The panel on Analyse, Play and Local: the ways a game starts on this page
/// as plain rows, then this page's games with each one's age. Clicking a
/// game opens it on this page's board, exactly as it was kept.
struct GamesPanel: View {
    @Environment(AppState.self) private var state
    let scope: GameScope
    @State private var filter = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            actions.padding(.horizontal, 8)
            ListTitle(symbol: scope.symbol, title: scope.title, count: state.games(in: scope).count)
                .padding(.horizontal, 8).padding(.top, 14)
            FilterField(text: $filter).padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
            ScrollView { list.padding(.bottom, 12) }
                .scrollIndicators(.never)
        }
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 1) {
            switch scope {
            case .bots:
                PanelRow(symbol: "plus", title: "New bot game", keys: "⌘2") { state.openBotPicker() }
            case .local:
                PanelRow(symbol: "wifi", title: "People on this network", keys: "⌘4") { state.closeLocalGame() }
            case .saved, .all:
                PanelRow(symbol: "plus", title: "New game", keys: "⌘N") { state.newBoard() }
                PanelRow(symbol: "doc.text", title: "Paste PGN or FEN", keys: "⌘I") { state.openImport(.paste) }
                PanelRow(symbol: "globe", title: "chess.com games", keys: "⇧⌘I") { state.openImport(.chessCom) }
                PanelRow(symbol: "globe.europe.africa", title: "Lichess games", keys: "⌥⌘I") { state.openImport(.lichess) }
            }
        }
    }

    /// The scope's games (filtered), or a hint when it has none.
    @ViewBuilder private var list: some View {
        let games = state.games(in: scope)
        let shown = games.filter { matches($0.row.title, filter: filter) }
        if games.isEmpty {
            PanelHint(text: scope.empty)
        } else if shown.isEmpty {
            PanelHint(text: "No matches")
        } else {
            LazyVStack(spacing: 1) { ForEach(shown) { ListedGameItem(game: $0) } }
                .padding(.horizontal, 8)
        }
    }
}
