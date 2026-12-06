import SwiftUI

/// The menu bar app's tabs. They're its own navigation, kept apart from the
/// window's page: browsing games here doesn't move the window. Only the
/// board is shared, so opening a game or a puzzle here shows it there too.
enum MenuTab: String, CaseIterable {
    case games, board, moves, puzzles

    var title: String {
        switch self {
        case .games: "Games"
        case .board: "Board"
        case .moves: "Moves"
        case .puzzles: "Puzzles"
        }
    }

    var symbol: String {
        switch self {
        case .games: "list.bullet"
        case .board: "checkerboard.rectangle"
        case .moves: "list.number"
        case .puzzles: "puzzlepiece"
        }
    }
}

/// The tab bar along the bottom: an icon and a name for each tab, a pill
/// sliding under the open one, and a red dot on Games when a live game has
/// moves you haven't seen, and on Board while its game is live.
struct MenuTabBar: View {
    @Environment(AppState.self) private var state
    @Binding var tab: MenuTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(MenuTab.allCases, id: \.self) { item in
                MenuTabButton(item: item, chosen: tab == item, alert: alert(on: item), pill: pill) {
                    withAnimation(Theme.snap) { tab = item }
                }
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.card))
    }

    private func alert(on item: MenuTab) -> Bool {
        switch item {
        case .games: state.unseenMoveCount > 0
        case .board: state.following != nil
        case .moves, .puzzles: false
        }
    }
}

private struct MenuTabButton: View {
    let item: MenuTab
    let chosen: Bool
    let alert: Bool
    let pill: Namespace.ID
    let choose: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 5) {
                Image(systemName: item.symbol).font(.system(size: 11, weight: .semibold))
                Text(item.title).font(Theme.ui(11.5, .semibold))
            }
            .foregroundStyle(chosen ? Theme.chipText : hovering ? Theme.text : Theme.dim)
            .frame(maxWidth: .infinity).frame(height: 30)
            .background {
                if chosen { Capsule().fill(Theme.chip).matchedGeometryEffect(id: "pill", in: pill) }
            }
            .overlay(alignment: .topTrailing) {
                if alert { LiveDot(size: 6).padding(.top, 5).padding(.trailing, 10) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // The tabs are clicked, not tabbed to; a focus ring clips the bar's end.
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}
