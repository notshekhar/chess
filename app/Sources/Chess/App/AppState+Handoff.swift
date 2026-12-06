import Foundation

/// Handing the menu bar app's game to the window: it's saved (if it wasn't)
/// and the window opens that save, so both boards then show the same game,
/// each free to wander from it.
extension AppState {
    func openInWindow() {
        if shownGame == nil { saveGame(named: suggestedTitle) }
        guard let shown = shownGame else { return }
        let window = AppState.shared
        let rows = shown.kind == .bot ? botGames : savedGames
        if let row = rows.first(where: { $0.id == shown.id }) {
            shown.kind == .bot ? window.openBotGame(row) : window.openSaved(row)
        }
        MainWindow.show(window)
    }
}
