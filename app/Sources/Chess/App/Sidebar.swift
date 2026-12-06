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
            LazyVStack(spacing: 1) { ForEach(shown) { item($0) } }
                .padding(.horizontal, 8)
        }
    }

    /// A save shows who won; a bot game how you did, and opens as history.
    private func item(_ game: ListedGame) -> some View {
        switch game.kind {
        case .saved:
            GameItem(row: game.row, isOpen: state.savedID == game.id, mark: .result(game.row.result)) { state.openSaved(game.row) }
        case .bot:
            GameItem(row: game.row, isOpen: state.historyID == game.id, mark: .outcome(game.row.title)) { state.openBotGame(game.row) }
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
        // The game on the board knows best: it may have just ended, or been stopped.
        let live = open ? state.following != nil : row.isLive
        HStack(spacing: 8) {
            if live { LiveDot(size: 8).help("Live: still being played") } else { mark }
            Text(row.title).font(Theme.ui(13, open ? .semibold : .regular))
                .foregroundStyle(open ? Theme.text : Color(hex: 0xd0d0d0)).lineLimit(1)
            Spacer(minLength: 4)
            if hovering {
                Button { state.deleteSaved(row) } label: { Image(systemName: "trash").font(.system(size: 10.5)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Delete")
            } else if let unseen = state.unseenMoves[row.id], !open {
                NewMovesBadge(count: unseen)
            } else if let progress = state.reviewProgress(of: row.id) {
                ReviewRing(progress: progress)
            } else if live {
                Text("LIVE").font(Theme.caps(9.5)).tracking(0.8).foregroundStyle(Theme.fail)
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

/// Moves played in a live game since you last looked at it.
private struct NewMovesBadge: View {
    let count: Int

    var body: some View {
        Text("+\(count)")
            .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 6).frame(height: 17)
            .background(Capsule().fill(Theme.fail))
            .contentTransition(.numericText())
            .animation(Theme.snap, value: count)
            .help(count == 1 ? "1 new move since you last looked" : "\(count) new moves since you last looked")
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
