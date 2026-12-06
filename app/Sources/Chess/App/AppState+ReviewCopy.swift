import Foundation

/// Review on a finished bot or local game: the game goes into your saved
/// games (once: its copy is found again by where it came from) and opens on
/// Analyse, where it's reviewed. The bot and local lists keep the game as played.
extension AppState {
    func reviewInGames() {
        guard isGamePage, let source = historyID else { return }
        match?.cardDismissed = true
        saveShownGame()
        do {
            let store = try store
            let id = try store.copy(of: source) ?? copyIntoGames(source, store: store)
            refreshSaved()
            if let row = savedGames.first(where: { $0.id == id }) { openSaved(row) }
        } catch {
            notice = "Couldn't copy the game for review: \(error.localizedDescription)"
        }
    }

    /// "Won vs Club · 2026.12.07": the game's own title, dated, since the saved list mixes every kind of game.
    private func copyIntoGames(_ source: Int64, store: GameStore) throws -> Int64 {
        guard var game = try store.load(source), let row = (botGames + localGames).first(where: { $0.id == source }) else {
            throw GameStore.Failure.sqlite("the game isn't there any more")
        }
        // A copy is a save: nothing in it is still being played.
        game.local = nil
        let date = game.tags["Date"].map { " · \($0)" } ?? ""
        return try store.saveCopy(game, title: row.title + date, moves: row.moves, of: source)
    }
}
