import Foundation

/// A saved or bot game saves itself: moves, analysis, the review and where
/// you were, a moment after each change, and at once when the board moves on
/// to another game. Only a game never saved has a Save button.
extension AppState {
    /// The saved or bot game on the board: its row, which list, and its name.
    var shownGame: (id: Int64, kind: GameStore.Kind, title: String)? {
        if let savedID, let savedTitle { return (savedID, .saved, savedTitle) }
        if let historyID, let row = botGames.first(where: { $0.id == historyID }) { return (historyID, .bot, row.title) }
        if let historyID, let row = localGames.first(where: { $0.id == historyID }) { return (historyID, .local, row.title) }
        return nil
    }

    /// Changes come in bursts (stepping through moves, a search finishing),
    /// so the save waits for them to settle.
    private static let autosaveDelay: Duration = .seconds(1.5)

    func scheduleAutosave() {
        autosave?.cancel()
        guard shownGame != nil else { return }
        autosave = Task {
            try? await Task.sleep(for: Self.autosaveDelay)
            guard !Task.isCancelled else { return }
            saveShownGame()
        }
    }

    /// Writes the game on the board to its row now.
    func saveShownGame() {
        autosave?.cancel()
        autosave = nil
        guard let game = shownGame else { return }
        do {
            try store.save(snapshot, title: game.title, moves: tree.mainline.count, id: game.id, kind: game.kind)
            refreshSaved()
        } catch {
            notice = error.localizedDescription
        }
    }

    /// The board is about to show another game: a change still waiting is
    /// saved, and a running review of a saved game carries on in the background.
    func leaveShownGame() {
        if autosave != nil { saveShownGame() }
        setReviewAside()
    }
}
