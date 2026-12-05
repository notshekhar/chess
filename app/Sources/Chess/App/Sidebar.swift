import SwiftUI

/// The games panel beside the rail (⌘B), as in loop's desktop app: its
/// title, the ways a game starts or comes in as plain rows, then every saved
/// game with its age. Clicking a game opens it exactly as it was saved.
struct Sidebar: View {
    @Environment(AppState.self) private var state
    @State private var filter = ""
    @AppStorage("savedCollapsed") private var savedCollapsed = false
    @AppStorage("botGamesCollapsed") private var botCollapsed = false
    static let width: CGFloat = 256

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chess").font(Theme.ui(17, .semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            actions.padding(.horizontal, 8)
            FilterField(text: $filter).padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    section("SAVED", rows: state.savedGames, collapsed: $savedCollapsed,
                            empty: "Press Save (⌘S) on any game to keep it here, analysis and all.") { row in
                        GameItem(row: row, isOpen: state.savedID == row.id, mark: .result(row.result)) { state.openSaved(row) }
                    }
                    section("BOT GAMES", rows: state.botGames, collapsed: $botCollapsed,
                            empty: "Games against a bot land here when they end, reviewed.") { row in
                        GameItem(row: row, isOpen: state.historyID == row.id, mark: .outcome(row.title)) { state.openBotGame(row) }
                    }
                }
                .padding(.bottom, 12)
            }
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

    /// A collapsible list: its name and count, then its games (filtered) or a hint when it has none.
    private func section(_ title: String, rows: [SavedGameRow], collapsed: Binding<Bool>, empty: String,
                         @ViewBuilder item: @escaping (SavedGameRow) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(Theme.snap) { collapsed.wrappedValue.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(title).font(Theme.caps(10)).tracking(0.8)
                    Text("\(rows.count)").font(Theme.ui(10.5, .semibold).monospacedDigit())
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(collapsed.wrappedValue ? -90 : 0))
                }
                .foregroundStyle(Theme.faint)
                .padding(.horizontal, 18).frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !collapsed.wrappedValue {
                let shown = matching(rows)
                if rows.isEmpty {
                    Text(empty).font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
                        .padding(.horizontal, 18).padding(.top, 2).padding(.bottom, 8)
                } else if shown.isEmpty {
                    Text("No matches").font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
                        .padding(.horizontal, 18).padding(.bottom, 8)
                } else {
                    LazyVStack(spacing: 1) { ForEach(shown) { item($0) } }
                        .padding(.horizontal, 8).padding(.bottom, 8)
                }
            }
        }
    }

    private func matching(_ rows: [SavedGameRow]) -> [SavedGameRow] {
        let words = filter.lowercased().split(separator: " ")
        guard !words.isEmpty else { return rows }
        return rows.filter { row in words.allSatisfy { row.title.lowercased().contains($0) } }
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

/// One game in a list: a dot for how it went, its title, and how long ago.
private struct GameItem: View {
    @Environment(AppState.self) private var state
    let row: SavedGameRow
    let isOpen: Bool
    let mark: GameMark
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        let open = isOpen
        HStack(spacing: 8) {
            mark
            Text(row.title).font(Theme.ui(13, open ? .semibold : .regular))
                .foregroundStyle(open ? Theme.text : Color(hex: 0xd0d0d0)).lineLimit(1)
            Spacer(minLength: 4)
            if hovering {
                Button { state.deleteSaved(row) } label: { Image(systemName: "trash").font(.system(size: 10.5)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Delete")
            } else if let progress = state.reviewProgress(of: row.id) {
                ReviewRing(progress: progress)
            } else {
                Text(age(row.createdAt)).font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
            }
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(open ? Theme.raised : hovering ? Theme.card : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: self.open)
        .onHover { hovering = $0 }
        .pointerCursor()
        .help("\(row.moves / 2 + row.moves % 2) moves · \(row.result)")
        .contextMenu {
            Button("Open", action: self.open)
            Divider()
            Button("Delete", role: .destructive) { state.deleteSaved(row) }
        }
    }

    /// "now", "5m", "3h", "2d", "4w", "1y": the age in its largest unit.
    private func age(_ date: Date) -> String {
        let seconds = max(0, Date().timeIntervalSince(date))
        let units: [(Double, String)] = [(31_536_000, "y"), (604_800, "w"), (86_400, "d"), (3600, "h"), (60, "m")]
        for (size, suffix) in units where seconds >= size { return "\(Int(seconds / size))\(suffix)" }
        return "now"
    }
}

/// A review under way: a ring filling with its progress and the percent beside it.
private struct ReviewRing: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 5) {
            Text("\(Int(progress * 100))%").font(Theme.ui(10.5).monospacedDigit()).foregroundStyle(Theme.dim)
            ZStack {
                Circle().stroke(Theme.raised, lineWidth: 2)
                Circle().trim(from: 0, to: max(0.04, progress))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Theme.snap, value: progress)
            }
            .frame(width: 11, height: 11)
        }
        .help("Reviewing, \(Int(progress * 100))% done; it carries on when you open another game")
    }
}

/// How a game went, as a small dot. A saved game shows who won (white,
/// black, or hollow for a draw); a bot game shows how you did (green won,
/// red lost, grey drew), read from its "Won vs Club" title.
private enum GameMark: View {
    case result(String)
    case outcome(String)

    var body: some View {
        Group {
            switch self {
            case .result("1-0"): Circle().fill(Color(hex: 0xf4f4f4))
            case .result("0-1"): Circle().fill(Color(hex: 0x3d354f)).overlay(Circle().stroke(Color(hex: 0x7a6f92), lineWidth: 1))
            case .result("1/2-1/2"), .outcome(_) where drew: Circle().stroke(Theme.dim, lineWidth: 1.5)
            case .outcome(let title): Circle().fill(title.hasPrefix("Won") ? Theme.good : Theme.fail)
            case .result: Circle().fill(Theme.raised)
            }
        }
        .frame(width: 8, height: 8)
    }

    private var drew: Bool {
        if case .outcome(let title) = self { return title.hasPrefix("Drew") }
        return false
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
