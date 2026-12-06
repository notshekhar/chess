import SwiftUI

/// The window's pages, one per rail button (Appearance sits at the rail's
/// foot). Each is its own view (Pages/), built from the shared board stage
/// and cards; `AppState.page` says which one shows.
enum Page: Hashable {
    case analyse, play, puzzles, appearance

    /// The pages at the top of the rail.
    static let places: [Page] = [.analyse, .play, .puzzles]

    var title: String {
        switch self {
        case .analyse: "Analyse"
        case .play: "Play a bot"
        case .puzzles: "Puzzles"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .analyse: "checkerboard.rectangle"
        case .play: "cpu"
        case .puzzles: "puzzlepiece"
        case .appearance: "paintpalette"
        }
    }

    var keys: String {
        switch self {
        case .analyse: "⌘1"
        case .play: "⌘2"
        case .puzzles: "⌘3"
        case .appearance: "⌘,"
        }
    }
}

extension AppState {
    /// A rail button or menu item: go to that page (Play and Appearance
    /// toggle their panel when you're already there).
    func open(_ place: Page) {
        switch place {
        case .analyse:
            // The puzzle's position stays on the board to analyse.
            if page == .puzzles { closePuzzles() }
            showBotPicker = false
            editingBoard = nil
            turn(to: .analyse)
        case .play:
            if match == nil || page != .play { openBotPicker() } else { closeBotPicker() }
        case .puzzles: openPuzzles()
        case .appearance:
            if page == .appearance { closeAppearance() } else { openAppearance() }
        }
    }

    /// A game came onto the board (opened, imported, a new board): it's
    /// analysed, so whatever page you were on gives way, a puzzle included.
    func showAnalysis() {
        leavePuzzles()
        showBotPicker = false
        editingBoard = nil
        turn(to: .analyse)
    }

    /// Changes page with the window's page transition.
    func turn(to next: Page) {
        guard page != next else { return }
        withAnimation(Theme.snap) { page = next }
    }
}
