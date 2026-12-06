import SwiftUI

/// A game in the games panel or the menu bar's Games tab, opened the way
/// its list says: a save as it was saved, a bot game as history. `opened`
/// runs after, so the menu bar can turn to its board.
struct ListedGameItem: View {
    @Environment(AppState.self) private var state
    let game: ListedGame
    var opened: () -> Void = {}

    var body: some View {
        switch game.kind {
        case .saved:
            GameItem(row: game.row, isOpen: state.savedID == game.id, mark: .result(game.row.result)) {
                state.openSaved(game.row)
                opened()
            }
        case .bot, .local:
            GameItem(row: game.row, isOpen: state.historyID == game.id,
                     mark: game.row.result == "*" ? .playing : .outcome(game.row.title)) {
                if game.kind == .bot { state.openBotGame(game.row) } else { state.openLocalGame(game.row) }
                opened()
            }
        }
    }
}

/// One game in a list: a dot for how it went, its title, and how long ago.
struct GameItem: View {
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
}

/// "now", "5m", "3h", "2d", "4w", "1y": an age in its largest unit, for panel rows.
func age(_ date: Date) -> String {
    let seconds = max(0, Date().timeIntervalSince(date))
    let units: [(Double, String)] = [(31_536_000, "y"), (604_800, "w"), (86_400, "d"), (3600, "h"), (60, "m")]
    for (size, suffix) in units where seconds >= size { return "\(Int(seconds / size))\(suffix)" }
    return "now"
}

/// Moves played in a live game since you last looked at it.
struct NewMovesBadge: View {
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
struct ReviewRing: View {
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
enum GameMark: View {
    case result(String)
    case outcome(String)
    /// A game still being played (a bot game you left to come back to).
    case playing

    var body: some View {
        Group {
            switch self {
            case .result("1-0"): Circle().fill(Color(hex: 0xf4f4f4))
            case .result("0-1"): Circle().fill(Color(hex: 0x3d354f)).overlay(Circle().stroke(Color(hex: 0x7a6f92), lineWidth: 1))
            case .result("1/2-1/2"), .outcome(_) where drew: Circle().stroke(Theme.dim, lineWidth: 1.5)
            case .outcome(let title): Circle().fill(title.hasPrefix("Won") ? Theme.good : Theme.fail)
            case .result: Circle().fill(Theme.raised)
            case .playing: Circle().fill(Theme.accent)
            }
        }
        .frame(width: 8, height: 8)
    }

    private var drew: Bool {
        if case .outcome(let title) = self { return title.hasPrefix("Drew") }
        return false
    }
}
