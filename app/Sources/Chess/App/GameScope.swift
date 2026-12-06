import SwiftUI

/// Which games the panel lists, picked from one menu above the list as
/// loop's desktop picks a project: everything, your saves, or bot games.
enum GameScope: String, CaseIterable {
    case all, saved, bots

    var title: String {
        switch self {
        case .all: "All games"
        case .saved: "Saved games"
        case .bots: "Bot games"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .saved: "bookmark"
        case .bots: "cpu"
        }
    }

    /// What the list says when the scope has no games yet.
    var empty: String {
        switch self {
        case .all: "Games you import, save or play against a bot land here, analysis and all."
        case .saved: "Imported games and anything you save (⌘S) land here, analysis and all."
        case .bots: "Games against a bot land here when they end, reviewed."
        }
    }
}

/// A game in the list and which list it's from, so it opens the right way.
struct ListedGame: Identifiable {
    let row: SavedGameRow
    let kind: GameStore.Kind
    var id: Int64 { row.id }
}

extension AppState {
    /// The scope's games, newest first by when each was created.
    func games(in scope: GameScope) -> [ListedGame] {
        let saved = savedGames.map { ListedGame(row: $0, kind: .saved) }
        let bots = botGames.map { ListedGame(row: $0, kind: .bot) }
        switch scope {
        case .saved: return saved
        case .bots: return bots
        case .all: return (saved + bots).sorted { ($0.row.createdAt, $0.row.id) > ($1.row.createdAt, $1.row.id) }
        }
    }
}

/// The scope as a full-width row: its icon, name and count; click for the
/// others, each with its count and a tick on the one shown.
struct GameScopeMenu: View {
    @Environment(AppState.self) private var state
    @Binding var scope: GameScope
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 9) {
                Image(systemName: scope.symbol).font(.system(size: 12, weight: .medium)).frame(width: 16)
                Text(scope.title).font(Theme.ui(12.5, .medium))
                Text("\(state.games(in: scope).count)").font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering || open ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
        .help("Show all games, your saved games, or bot games")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(spacing: 1) {
                ForEach(GameScope.allCases, id: \.self) { option in
                    ScopeOption(option: option, count: state.games(in: option).count, chosen: option == scope) {
                        scope = option
                        open = false
                    }
                }
            }
            .padding(5)
            .frame(width: 220)
            .background(Theme.card)
        }
    }
}

private struct ScopeOption: View {
    let option: GameScope
    let count: Int
    let chosen: Bool
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 9) {
                Image(systemName: option.symbol).font(.system(size: 12, weight: .medium)).frame(width: 16)
                Text(option.title).font(Theme.ui(12.5, chosen ? .semibold : .regular))
                Spacer(minLength: 0)
                Text("\(count)").font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accentSoft)
                    .opacity(chosen ? 1 : 0)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 8).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(hovering ? Theme.raised : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}
