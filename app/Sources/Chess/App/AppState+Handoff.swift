import Foundation

/// Handing the menu bar app's game to the window: it's saved (if it wasn't)
/// and the window opens that save, so both boards then show the same game,
/// each free to wander from it.
extension AppState {
    func openInWindow() {
        if shownGame == nil { saveGame(named: suggestedTitle) }
        guard let shown = shownGame else { return }
        let window = AppState.shared
        switch shown.kind {
        case .saved: savedGames.first { $0.id == shown.id }.map(window.openSaved)
        case .bot: botGames.first { $0.id == shown.id }.map(window.openBotGame)
        case .local: localGames.first { $0.id == shown.id }.map(window.openLocalGame)
        }
        MainWindow.show(window)
    }
}
