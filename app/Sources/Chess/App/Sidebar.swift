import SwiftUI

/// The games panel beside the rail (⌘B), as in loop's desktop app: its
/// title, the ways a game starts or comes in as plain rows, then one list of
/// games under a scope menu (all, saved or bot games) with each game's age.
/// Clicking a game opens it exactly as it was saved.
struct Sidebar: View {
    @Environment(AppState.self) private var state
    @State private var filter = ""
    @AppStorage("gameScope") private var scope = GameScope.saved
    static let width: CGFloat = 256

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chess").font(Theme.ui(17, .semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            actions.padding(.horizontal, 8)
            GameScopeMenu(scope: $scope).padding(.horizontal, 8).padding(.top, 14)
            FilterField(text: $filter).padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
            ScrollView { list.padding(.bottom, 12) }
                .scrollIndicators(.never)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar, ignoresSafeAreaEdges: [])
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.hairline).frame(width: 1) }
    }

    private var actions: some View {
        VStack(spacing: 1) {
            PanelRow(symbol: "plus", title: "New game", keys: "⌘N") { state.newBoard() }
            PanelRow(symbol: "doc.text", title: "Paste PGN or FEN", keys: "⌘I") { state.openImport(.paste) }
            PanelRow(symbol: "globe", title: "chess.com games", keys: "⇧⌘I") { state.openImport(.chessCom) }
            PanelRow(symbol: "globe.europe.africa", title: "Lichess games", keys: "⌥⌘I") { state.openImport(.lichess) }
        }
    }

    /// The scope's games (filtered), or a hint when it has none.
    @ViewBuilder private var list: some View {
        let games = state.games(in: scope)
        let shown = matching(games)
        if games.isEmpty {
            hint(scope.empty)
        } else if shown.isEmpty {
            hint("No matches")
        } else {
            LazyVStack(spacing: 1) { ForEach(shown) { ListedGameItem(game: $0) } }
                .padding(.horizontal, 8)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
            .padding(.horizontal, 18).padding(.top, 4)
    }

    private func matching(_ games: [ListedGame]) -> [ListedGame] {
        let words = filter.lowercased().split(separator: " ")
        guard !words.isEmpty else { return games }
        return games.filter { game in words.allSatisfy { game.row.title.lowercased().contains($0) } }
    }
}

/// One of the panel's actions: an icon, what it does, and its keys on hover.
private struct PanelRow: View {
    let symbol: String
    let title: String
    let keys: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 12.5, weight: .medium)).frame(width: 18)
                    .foregroundStyle(hovering ? Theme.text : Theme.dim)
                Text(title).font(Theme.ui(13)).foregroundStyle(hovering ? Theme.text : Color(hex: 0xd0d0d0))
                Spacer(minLength: 0)
                if hovering { Text(keys).font(Theme.ui(11)).foregroundStyle(Theme.faint) }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}

/// A search-style filter box.
private struct FilterField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.faint)
            TextField("Filter games", text: $text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .focused($focused)
                .onKeyPress(.escape) { text = ""; focused = false; return .handled }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(Theme.faint) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(focused ? Theme.raised : Theme.card))
    }
}

/// Shows or hides the games panel (⌘B).
struct SidebarToggle: View {
    @Environment(AppState.self) private var state
    var body: some View {
        Button { state.toggleSidebar() } label: { Image(systemName: "sidebar.left") }
            .buttonStyle(IconButtonStyle())
            .help(state.showSidebar ? "Hide the games panel (⌘B)" : "Show the games panel (⌘B)")
    }
}
