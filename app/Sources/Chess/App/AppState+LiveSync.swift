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
        for row in savedGames where row.isLive && row.id != shownGame?.id {
            await syncParked(row)
        }
    }

    private func syncParked(_ row: SavedGameRow) async {
        guard let link = ((try? store.load(row.id)) ?? nil)?.liveLink,
              let (fetched, game) = try? await fetchLive(link),
              // Opened while we asked: the board follows it now.
              row.id != shownGame?.id,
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
