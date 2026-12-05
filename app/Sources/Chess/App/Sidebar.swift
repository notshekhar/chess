import SwiftUI

/// The collapsible sidebar (⌘B), like Ping's: the window buttons and its
/// own actions in the top row, a filter, then every saved game. Clicking a
/// game opens it exactly as it was saved.
struct Sidebar: View {
    @Environment(AppState.self) private var state
    @State private var filter = ""
    static let width: CGFloat = 256

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Spacer()
                Button { state.newBoard() } label: { Image(systemName: "plus") }
                    .buttonStyle(IconButtonStyle()).help("New game (⌘N)")
                SidebarToggle()
            }
            .padding(.horizontal, 10)
            .frame(height: MainWindow.barHeight)

            FilterField(text: $filter).padding(.horizontal, 12).padding(.bottom, 12)

            HStack {
                Text("SAVED GAMES").font(Theme.caps(10)).tracking(0.8).foregroundStyle(Theme.faint)
                Spacer()
                Text("\(state.savedGames.count)").font(Theme.ui(10.5, .semibold).monospacedDigit()).foregroundStyle(Theme.faint)
            }
            .padding(.horizontal, 18).frame(height: 22)

            list
            footer
        }
        .frame(width: Self.width)
        .background(Theme.sidebar, ignoresSafeAreaEdges: [])
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.hairline).frame(width: 1) }
    }

    private var games: [SavedGameRow] {
        let words = filter.lowercased().split(separator: " ")
        guard !words.isEmpty else { return state.savedGames }
        return state.savedGames.filter { row in words.allSatisfy { row.title.lowercased().contains($0) } }
    }

    @ViewBuilder private var list: some View {
        if state.savedGames.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "bookmark").font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.faint)
                Text("No saved games yet").font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.dim)
                Text("Press Save (⌘S) on any game to keep it here, analysis and all.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.faint).multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(games) { row in SavedGameItem(row: row) }
                    if games.isEmpty {
                        Text("No matches").font(Theme.ui(11.5)).foregroundStyle(Theme.faint).padding(.top, 12)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
            }
            .scrollIndicators(.never)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Button { state.openImport(.paste) } label: { Image(systemName: "square.and.arrow.down") }
                .buttonStyle(FlatButtonStyle()).help("Paste a PGN or FEN (⌘I)")
            footerButton("chess.com", help: "A chess.com player's games, or a game or event link (⇧⌘I)") { state.openImport(.chessCom) }
            footerButton("Lichess", help: "A Lichess player's games, or a game or broadcast link (⌥⌘I)") { state.openImport(.lichess) }
        }
        .padding(12)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

/// The footer's site buttons share its width; their names alone fit it.
private func footerButton(_ title: String, help: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Text(title).lineLimit(1).frame(maxWidth: .infinity) }
        .buttonStyle(FlatButtonStyle())
        .help(help)
}

/// One saved game: its result, title, and when it was saved.
private struct SavedGameItem: View {
    @Environment(AppState.self) private var state
    let row: SavedGameRow
    @State private var hovering = false

    var body: some View {
        let open = state.savedID == row.id
        HStack(spacing: 9) {
            ResultMark(result: row.result)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(Theme.ui(12.5, open ? .semibold : .medium))
                    .foregroundStyle(open ? Theme.text : Color(hex: 0xdedede)).lineLimit(1)
                HStack(spacing: 4) {
                    Text(row.savedAt, format: .relative(presentation: .named))
                    Text("·")
                    Text("\(row.moves / 2 + row.moves % 2) moves")
                }
                .font(Theme.ui(10.5)).foregroundStyle(Theme.faint).lineLimit(1)
            }
            Spacer(minLength: 0)
            if hovering {
                Button { state.deleteSaved(row) } label: { Image(systemName: "trash") }
                    .buttonStyle(IconButtonStyle()).help("Delete")
            }
        }
        .padding(.horizontal, 8).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(open ? Theme.raised : hovering ? Theme.card : .clear))
        .overlay(alignment: .leading) {
            if open { Capsule().fill(Theme.accent).frame(width: 3, height: 20).offset(x: -4) }
        }
        .contentShape(Rectangle())
        .onTapGesture { state.openSaved(row) }
        .onHover { hovering = $0 }
        .pointerCursor()
        .contextMenu {
            Button("Open") { state.openSaved(row) }
            Divider()
            Button("Delete", role: .destructive) { state.deleteSaved(row) }
        }
    }
}

/// The game's result as a small coloured square: who won, or a draw.
private struct ResultMark: View {
    let result: String

    var body: some View {
        let (text, fill, ink): (String, Color, Color) = switch result {
        case "1-0": ("1-0", Color(hex: 0xf4f4f4), Theme.chipText)
        case "0-1": ("0-1", Color(hex: 0x3d354f), .white)
        case "1/2-1/2": ("½", Theme.raised, Theme.dim)
        default: ("·", Theme.raised, Theme.faint)
        }
        Text(text).font(Theme.ui(9.5, .bold).monospacedDigit()).foregroundStyle(ink)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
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

/// Shows or hides the sidebar (⌘B).
struct SidebarToggle: View {
    @Environment(AppState.self) private var state
    var body: some View {
        Button { state.toggleSidebar() } label: { Image(systemName: "sidebar.left") }
            .buttonStyle(IconButtonStyle())
            .help(state.showSidebar ? "Hide saved games (⌘B)" : "Show saved games (⌘B)")
    }
}
