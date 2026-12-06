import Foundation

/// Live games kept in sync while they aren't on the board: each saved game
/// still being played is checked now and then and its row brought up to
/// date, and the games list counts the moves you haven't seen yet. The game
/// on the board follows itself (AppState+Live).
extension AppState {
    /// Slower than the board's own poll: these are glanced at, not watched.
    static let backgroundSyncInterval: Duration = .seconds(10)

    /// Runs for the app's life, from boot.
    func watchLiveGames() {
        Task {
            while true {
                try? await Task.sleep(for: Self.backgroundSyncInterval)
                await syncParkedLiveGames()
            }
        }
    }

    /// One pass over the saved live games not on the board, one at a time
    /// so the sites see a single request from us at once.
    func syncParkedLiveGames() async {
        for row in savedGames where row.isLive && !Self.isOnABoard(row.id) {
            await syncParked(row)
        }
    }

    /// A game on the window's board or the menu bar app's follows itself;
    /// syncing it here too would write it twice and count moves you're watching.
    static func isOnABoard(_ id: Int64) -> Bool {
        boards.contains { $0.shownGame?.id == id }
    }

    private func syncParked(_ row: SavedGameRow) async {
        guard let link = ((try? store.load(row.id)) ?? nil)?.liveLink,
              let (fetched, game) = try? await fetchLive(link),
              // Opened while we asked: that board follows it now.
              !Self.isOnABoard(row.id),
              // Read again after the wait, so a save made meanwhile isn't overwritten.
              let saved = (try? store.load(row.id)) ?? nil,
              let (updated, newMoves) = saved.adopting(game, stillLive: fetched.live) else { return }
        do {
            try store.save(updated, title: row.title, moves: GameTree.rebuild(updated).0.mainline.count, id: row.id)
        } catch {
            return notice = "Couldn't keep \(row.title) in sync: \(error.localizedDescription)"
        }
        if newMoves > 0 { unseenMoves[row.id, default: 0] += newMoves }
        refreshSaved()
    }
}

extension AppState {
    /// Saved games still being played, the one on the board included —
    /// for the menu bar's live markers.
    var liveGameCount: Int {
        let parked = savedGames.filter { $0.isLive && $0.id != shownGame?.id }.count
        return parked + (following == nil ? 0 : 1)
    }

    /// Moves played in live games you haven't looked at yet, all together.
    var unseenMoveCount: Int { unseenMoves.values.reduce(0, +) }
}

/// Moves a live game makes while its own board is out of sight count as
/// unseen too: the menu bar app's game while it's closed, the window's while
/// it's hidden. Showing that board again marks them seen.
extension AppState {
    /// Whether this board can be seen: the window on screen, or the menu bar
    /// app dropped down or popped out.
    var onScreen: Bool {
        switch role {
        case .window: MainWindow.isShowing
        case .menu: MenuStatusItem.shared.isDroppedDown || MenuPopout.isOpen
        }
    }

    /// Both boards may follow the same game: the move counts once, by the
    /// first board showing it, and not at all if either is in view.
    func noteUnseen(_ moves: Int) {
        guard moves > 0, let id = savedID else { return }
        let showing = AppState.boards.filter { $0.savedID == id }
        guard !showing.contains(where: \.onScreen), showing.first === self else { return }
        unseenMoves[id, default: 0] += moves
    }

    /// This board just came into view: ready it, and its game's moves are seen.
    func cameOnScreen() {
        boot()
        if role == .menu { reloadSettings() }
        if let id = savedID { unseenMoves[id] = nil }
        // A board that sat hidden may hold a clock from its last poll; read the site now.
        syncLiveNow()
    }
}
