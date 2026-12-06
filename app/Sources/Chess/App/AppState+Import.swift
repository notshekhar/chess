import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Getting a game onto the board: paste a PGN or FEN, open a .pgn file, drop
/// one on the window, or start from an empty board.
extension AppState {
    /// Loads PGN or FEN text; on success the board shows the start of the game
    /// and the review starts in the background. `fromBlack` turns the board to
    /// the player who had black (a chess.com game of theirs).
    func load(_ text: String, fromBlack: Bool? = nil) {
        Task {
            do {
                try await loadGame(text, fromBlack: fromBlack)
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    func loadGame(_ text: String, fromBlack: Bool?) async throws {
        let game = try await client.call("load", ["text": text], as: LoadedGame.self)
        show(game)
        if let fromBlack { flipped = fromBlack }
        keepImported()
        withAnimation(Theme.snap) { showImport = false }
    }

    /// Whatever was pasted into a quick box: a chess.com or Lichess link, or PGN/FEN text.
    func quickLoad(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if OnlineSite.of(link: trimmed) != nil { openLink(trimmed) } else { load(trimmed) }
    }

    func newBoard() {
        show(LoadedGame(tags: [:], startFen: Self.startFen, plies: [], result: "*"))
    }

    func pasteGame() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            notice = "The clipboard has no PGN or FEN."
            return
        }
        load(text)
    }

    func openGamePanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "pgn") ?? .plainText, .plainText]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            notice = "Couldn't read \(url.lastPathComponent)."
            return
        }
        load(text)
    }

    /// Shows a game in place of whatever was on the board, ending a puzzle.
    private func show(_ game: LoadedGame) {
        showAnalysis()
        present(game)
        soundForNewGame()
        startReview()
    }

    /// Resets the board and everything about the last game to `game`.
    func present(_ game: LoadedGame) {
        leaveShownGame()
        keptLocalRecord = nil
        var tree = GameTree(startFen: game.startFen)
        var parent = GameTree.root
        for ply in game.plies { parent = tree.add(ply, after: parent) }
        // The game as played stays the mainline: anything tried after its
        // last move is a variation. A bare position (or a puzzle) is open.
        tree.gameEnd = game.plies.isEmpty ? nil : parent
        self.tree = tree
        savedID = nil
        historyID = nil
        savedTitle = nil
        match = nil
        following = nil
        thinkTimes = [:]
        tags = game.tags
        result = game.result
        notice = nil
        live.analysis = nil
        live.finished = [:]
        positions = [:]
        tracker = PieceTracker()
        tracker.update(to: placement(of: game.startFen))
        go(to: GameTree.root, animated: false)
    }

    // MARK: What the header and player bars say

    var whiteName: String { tags["White"].flatMap(nonEmpty) ?? "White" }
    var blackName: String { tags["Black"].flatMap(nonEmpty) ?? "Black" }
    var whiteElo: String? { tags["WhiteElo"].flatMap(nonEmpty) }
    var blackElo: String? { tags["BlackElo"].flatMap(nonEmpty) }

    /// "Sam Cornwell won" / "by checkmate", like the site's game card.
    var headline: (title: String, subtitle: String)? {
        let how = termination
        switch result {
        case "1-0": return ("\(whiteName) won", how)
        case "0-1": return ("\(blackName) won", how)
        case "1/2-1/2": return ("Draw", how)
        default: return nil
        }
    }

    private var termination: String {
        let last = tree.mainline.last.flatMap { tree[$0].ply }
        if last?.mate == true { return "by checkmate" }
        let said = (tags["Termination"] ?? "").lowercased()
        if said.contains("time") { return "on time" }
        if said.contains("resign") { return "by resignation" }
        if said.contains("abandon") { return "by abandonment" }
        if result == "1/2-1/2" { return said.contains("stalemate") ? "by stalemate" : "agreed" }
        return result == "*" ? "" : "by resignation"
    }
}

private func nonEmpty(_ s: String) -> String? {
    let trimmed = s.trimmingCharacters(in: .whitespaces)
    return trimmed.isEmpty || trimmed == "?" ? nil : trimmed
}
