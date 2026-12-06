import SwiftUI

/// Saving the board as it stands (⌘S asks for a name first) and opening
/// saved games again. Saving a game that came from the library updates that save.
extension AppState {
    /// Opened per call: see GameStore for why a long-lived connection isn't kept.
    var store: GameStore { get throws { try GameStore() } }

    /// ⌘S: asks for the game's name, filled in with the last one or a suggestion.
    func askToSave() {
        savePrompt = savedTitle ?? suggestedTitle
    }

    func saveGame(named name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            savedID = try store.save(snapshot, title: title.isEmpty ? suggestedTitle : title,
                                     moves: tree.mainline.count, id: savedID)
            savedTitle = title.isEmpty ? suggestedTitle : title
            savePrompt = nil
            refreshSaved()
        } catch {
            notice = error.localizedDescription
        }
    }

    /// An imported game (pasted, opened, or from chess.com or Lichess) is
    /// saved as it comes in, under its suggested name, so its review is kept
    /// and it can be left while that runs.
    func keepImported() {
        do {
            let title = suggestedTitle
            savedID = try store.save(snapshot, title: title, moves: tree.mainline.count, id: nil)
            savedTitle = title
            refreshSaved()
        } catch {
            notice = error.localizedDescription
        }
    }

    func refreshSaved() {
        do {
            savedGames = try store.list()
            botGames = try store.list(.bot)
            localGames = try store.list(.local)
        } catch {
            notice = error.localizedDescription
        }
    }

    /// A save opens on Analyse.
    func openSaved(_ row: SavedGameRow) {
        guard let saved = load(row) else { return }
        showAnalysis()
        restore(saved, gameID: row.id)
        library.saw(row.id, upTo: tree.gameLength)
        savedID = row.id
        savedTitle = row.title
        showImport = false
    }

    /// A bot or local game opens on its own page's board, as history.
    func openHistory(_ row: SavedGameRow, on page: Page) {
        turn(to: page)
        loadHistory(row)
    }

    /// A bot or local game onto the shown board, as history; its save, or nil if it can't be read.
    @discardableResult
    func loadHistory(_ row: SavedGameRow) -> SavedGame? {
        guard let saved = load(row) else { return nil }
        restore(saved, gameID: row.id)
        historyID = row.id
        return saved
    }

    /// A game copied onto Analyse as a board of its own, not tied to any row.
    func showOnAnalyse(_ game: SavedGame) {
        showAnalysis()
        restore(game, gameID: nil)
    }

    private func load(_ row: SavedGameRow) -> SavedGame? {
        guard let saved = (try? store.load(row.id)) ?? nil else {
            notice = "Couldn't open that game."
            return nil
        }
        return saved
    }

    /// Deletes a save or a kept bot game: both are rows of the same table.
    func deleteSaved(_ row: SavedGameRow) {
        cancelBackgroundReview(of: row.id)
        do {
            try store.delete(row.id)
        } catch {
            notice = error.localizedDescription
        }
        if savedID == row.id {
            savedID = nil
            savedTitle = nil
        }
        if historyID == row.id { historyID = nil }
        refreshSaved()
    }

    /// Everything worked out so far: the tree, the review (finished or not)
    /// every finished engine search and the think times of moves played here.
    var snapshot: SavedGame {
        let reviewed = review.nodes.isEmpty ? nil
            : SavedGame.Review(nodes: review.nodes, evals: review.evals, verdicts: review.verdicts, summary: review.summary,
                               rules: SavedGame.Review.currentRules)
        return SavedGame(startFen: tree[GameTree.root].fen, entries: tree.entries, current: current,
                         tags: tags, result: result, flipped: flipped, review: reviewed, analyses: live.finished,
                         thinkTimes: thinkTimes, liveLink: following?.link, gameEnd: tree.gameEnd, local: localRecordNow,
                         bot: botRecordNow)
    }

    /// A chess.com or bot game is named by who you played: "vs Shashi". Other games
    /// get "Sam vs Shashi · 2026.12.04", an analysis its opening moves.
    var suggestedTitle: String {
        if isChessComGame || tags["Event"] == Self.botEvent {
            // The board turns to your side when a chess.com game loads.
            return "vs \(flipped ? whiteName : blackName)"
        }
        if !tags.isEmpty {
            let date = tags["Date"].map { " · \($0)" } ?? ""
            return "\(whiteName) vs \(blackName)\(date)"
        }
        let opening = tree.mainline.prefix(6).compactMap { tree[$0].ply?.san }
        return opening.isEmpty ? "Analysis" : "Analysis: " + opening.joined(separator: " ")
    }

    private var isChessComGame: Bool {
        [tags["Site"], tags["Link"]].contains { $0?.lowercased().contains("chess.com") == true }
    }

    /// Puts a kept game on the shown board, tied to no row until the caller says which.
    private func restore(_ saved: SavedGame, gameID: Int64?) {
        let (rebuilt, ids) = GameTree.rebuild(saved)
        leaveShownGame()
        savedID = nil
        savedTitle = nil
        historyID = nil
        keptLocalRecord = saved.local
        tree = rebuilt
        tags = saved.tags
        result = saved.result
        flipped = saved.flipped
        match = nil
        following = nil
        notice = nil
        live.analysis = nil
        live.finished = saved.analyses ?? [:]
        thinkTimes = Dictionary(uniqueKeysWithValues: (saved.thinkTimes ?? [:]).compactMap { old, seconds in
            ids[old].map { ($0, seconds) }
        })
        positions = [:]
        tracker = PieceTracker()
        tracker.update(to: placement(of: saved.startFen))
        // Play and Local boards are never reviewed: Review copies the game to Analyse.
        if isGamePage { dropReview() } else { restoreReview(saved.review, ids: ids, gameID: gameID) }
        go(to: ids[saved.current] ?? GameTree.root, animated: false)
        // Left while it was live: catch up on the moves missed, and keep following.
        if let link = saved.liveLink, saved.result == "*" { follow(link, checkNow: true) }
    }

    /// A review still running in the background (a re-run, say) comes back on
    /// screen first; else the saved one, which, if it was cut short or the game
    /// grew since, keeps what it found and reviews the rest. One rated under
    /// older rules is redone from the start.
    private func restoreReview(_ saved: SavedGame.Review?, ids: [Int: Int], gameID: Int64?) {
        if let gameID, resumeBackgroundReview(for: gameID) { return }
        guard let r = saved, r.isCurrent else { return startReview() }
        review = ReviewState(nodes: r.nodes.compactMap { ids[$0] }, evals: r.evals, verdicts: r.verdicts, summary: r.summary)
        if r.summary == nil || review.nodes != tree.mainline { startReview(keepingResults: true) }
    }
}
