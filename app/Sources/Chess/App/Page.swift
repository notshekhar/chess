import SwiftUI

/// The window's pages, one per rail button (Settings sits at the rail's
/// foot). Each is its own view (Pages/), built from the shared board stage
/// and cards; `AppState.page` says which one shows.
enum Page: Hashable {
    case analyse, play, puzzles, local, settings

    /// The pages at the top of the rail.
    static let places: [Page] = [.analyse, .play, .puzzles, .local]

    var title: String {
        switch self {
        case .analyse: "Analyse"
        case .play: "Play a bot"
        case .puzzles: "Puzzles"
        case .local: "Play on this network"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .analyse: "checkerboard.rectangle"
        case .play: "cpu"
        case .puzzles: "puzzlepiece"
        case .local: "wifi"
        case .settings: "gearshape"
        }
    }

    var keys: String {
        switch self {
        case .analyse: "⌘1"
        case .play: "⌘2"
        case .puzzles: "⌘3"
        case .local: "⌘4"
        case .settings: "⌘,"
        }
    }
}

extension Page {
    /// The games this page's panel lists; nil: its panel holds something else (Sidebar).
    var games: GameScope? {
        switch self {
        case .analyse: .saved
        case .play: .bots
        case .local: .local
        case .puzzles, .settings: nil
        }
    }
}

extension AppState {
    /// A rail button or menu item: go to that page (Play and Settings
    /// toggle their panel when you're already there).
    func open(_ place: Page) {
        switch place {
        case .analyse:
            editingBoard = nil
            turn(to: .analyse)
        case .play:
            editingBoard = nil
            // On Play already with no game running, the button shows or hides the bot picker.
            if page == .play, match?.isRunning != true { showBotPicker ? closeBotPicker() : openBotPicker() } else { turn(to: .play) }
        case .puzzles: openPuzzles()
        case .local:
            editingBoard = nil
            turn(to: .local)
        case .settings:
            if page == .settings { closeSettings() } else { openSettings() }
        }
    }

    /// A game is coming onto Analyse's board (opened, imported, a new board):
    /// that page comes up; every other page keeps its own board.
    func showAnalysis() {
        editingBoard = nil
        turn(to: .analyse)
    }

    /// Changes page, the page's own board coming with it.
    func turn(to next: Page) {
        guard page != next else { return }
        showBoard(of: next)
        // No crossfade: the board under the old page has already changed.
        page = next
    }
}
