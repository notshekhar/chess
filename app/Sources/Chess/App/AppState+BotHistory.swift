import SwiftUI

/// Every finished bot game is kept on its own list, apart from the games you
/// save: written when the game ends, and again once its review is done, so
/// reopening one shows the full analysis without running Stockfish again.
extension AppState {
    /// Keeps the game that just ended.
    func recordBotGame() {
        guard let match, let outcome = match.outcome else { return }
        do {
            historyID = try store.save(snapshot, title: Self.historyTitle(outcome.summary, bot: match.bot.name),
                                       moves: tree.mainline.count, id: nil, kind: .bot)
        } catch {
            notice = error.localizedDescription
        }
        refreshSaved()
    }

    /// The review finished: the kept game gets it.
    func updateBotHistory() {
        guard let historyID, let row = botGames.first(where: { $0.id == historyID }) else { return }
        _ = try? store.save(snapshot, title: row.title, moves: tree.mainline.count, id: historyID, kind: .bot)
    }

    func openBotGame(_ row: SavedGameRow) {
        openSaved(row)
        // It's history, not a save: ⌘S makes a save of its own.
        savedID = nil
        savedTitle = nil
        historyID = row.id
    }

    /// Review from the game-over card: the engine on, back to the first move,
    /// so the badges, verdicts and graph can be stepped through.
    func reviewBotGame() {
        match?.cardDismissed = true
        if !live.enabled { setEngine(true) }
        first()
    }

    func dismissGameOverCard() { match?.cardDismissed = true }

    /// "Won vs Club", "Lost vs Rookie", "Drew vs Expert".
    static func historyTitle(_ summary: String, bot: String) -> String {
        let word = summary.hasPrefix("You won") ? "Won" : summary.hasPrefix("Draw") ? "Drew" : "Lost"
        return "\(word) vs \(bot)"
    }
}
