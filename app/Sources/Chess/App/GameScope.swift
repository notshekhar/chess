import SwiftUI

/// Which games a list shows: the menu bar app picks any; in the window each
/// page's games panel has its own (Page.games).
enum GameScope: String, CaseIterable {
    case all, saved, bots, local

    var title: String {
        switch self {
        case .all: "All games"
        case .saved: "Saved games"
        case .bots: "Bot games"
        case .local: "Local games"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .saved: "bookmark"
        case .bots: "cpu"
        case .local: "wifi"
        }
    }

    /// What the list says when the scope has no games yet.
    var empty: String {
        switch self {
        case .all: "Games you import, save or play against a bot land here, analysis and all."
        case .saved: "Imported games and anything you save (⌘S) land here, analysis and all."
        case .bots: "Games against a bot land here when they end. Review opens one on Analyse."
        case .local: "Games against people on this network land here when they end. Review opens one on Analyse."
        }
    }
}

/// A game in the list and which list it's from, so it opens the right way.
struct ListedGame: Identifiable {
    let row: SavedGameRow
    let kind: GameStore.Kind
    var id: Int64 { row.id }
}

extension AppState {
    /// The scope's games, newest first by when each was created.
    func games(in scope: GameScope) -> [ListedGame] {
        let saved = savedGames.map { ListedGame(row: $0, kind: .saved) }
        let bots = botGames.map { ListedGame(row: $0, kind: .bot) }
        // Unfinished ones wait on the Local page, to be resumed.
        let local = localGames.filter { $0.result != "*" }.map { ListedGame(row: $0, kind: .local) }
        switch scope {
        case .saved: return saved
        case .bots: return bots
        case .local: return local
        case .all: return (saved + bots + local).sorted { ($0.row.createdAt, $0.row.id) > ($1.row.createdAt, $1.row.id) }
        }
    }
}
