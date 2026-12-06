import SwiftUI

/// Every finished bot game is kept on its own list, apart from the games you
/// save: written when the game ends, and again once its review is done, so
/// reopening one shows the full analysis without running Stockfish again.
extension AppState {
    /// Keeps the game that just ended.
    func recordBotGame() {
        guard let match, let outcome = match.outcome else { return }
        do {
            historyID = try store.save(snapshot, title: Self.historyTitle(outcome.summary, opponent: match.opponent.name),
                                       moves: tree.mainline.count, id: nil, kind: .bot)
        } catch {
            notice = error.localizedDescription
        }
        refreshSaved()
    }

    /// A finished bot game opens on Play, unless a game is being played there.
    func openBotGame(_ row: SavedGameRow) {
        guard match(on: .play)?.isRunning != true else { return notice = "Finish the game on Play first." }
        showBotPicker = false
        openHistory(row, on: .play)
    }

    func dismissGameOverCard() { match?.cardDismissed = true }

    /// "Won vs Club", "Lost vs Rookie", "Drew vs Rahul".
    static func historyTitle(_ summary: String, opponent: String) -> String {
        let word = summary.hasPrefix("You won") ? "Won" : summary.hasPrefix("Draw") ? "Drew" : "Lost"
        return "\(word) vs \(opponent)"
    }
}
