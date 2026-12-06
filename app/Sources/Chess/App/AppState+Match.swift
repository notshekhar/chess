import SwiftUI

/// A game on real clocks, against a bot (AppState+Bot) or a person on this
/// network (AppState+Lan): a move from the game's last position stops the
/// mover's clock and hands over the turn; the game ends by mate, a draw rule,
/// time, resignation or agreement, and is reviewed after.
extension AppState {
    /// How long after a person's clock reaches zero the other side claims the
    /// game: their own app ends it at once, and its word may be on the way.
    static let flagClaimDelay: Double = 2

    /// Puts a new game on this page's board, turned to your side. Play and
    /// Local never run the engine (isGamePage), so nothing needs switching off.
    func beginMatch(_ match: Match, tags: [String: String]) {
        present(LoadedGame(tags: tags, startFen: Self.startFen, plies: [], result: "*"))
        flipped = !match.youPlayWhite
        self.match = match
        watchFlag()
    }

    func resign() {
        guard let match, match.isRunning else { return }
        if case .person = match.opponent { return resignLocalGame() }
        finishMatch(winnerWhite: !match.youPlayWhite, how: "resignation")
    }

    /// Whether it's your move in the running game, wherever the board is looking.
    var yourTurn: Bool {
        guard let match, match.isRunning else { return false }
        return tree.whiteToMove(match.tip) == match.youPlayWhite
    }

    /// Whether you may move a piece now: always outside a match; in one, only
    /// on your turn, from the game's last move, and not while it's paused.
    var matchAllowsMove: Bool {
        guard let match, match.isRunning else { return true }
        return !match.isPaused && current == match.tip && position?.whiteToMove == match.youPlayWhite
    }

    /// A move played from the game's last position, by you or your opponent:
    /// it stops the mover's clock (adding the increment), stamps the clock on
    /// the move and hands the turn over. `clockLeft` is the mover's own
    /// reading, for a person's move that came over the network. The board
    /// comes back to the game for it, even if you were looking at an earlier move.
    func commitMatchMove(_ ply: Ply, after parent: Int, animated: Bool = true, clockLeft: Double? = nil) {
        guard var match, match.isRunning, !match.isPaused, parent == match.tip else { return }
        let moverWhite = tree.whiteToMove(parent)
        let spent = match.thinking()
        let left = clockLeft ?? (match.timeLeft(white: moverWhite) - spent + Double(match.clock.increment))
        match.setTimeLeft(left, white: moverWhite)
        let id = tree.add(match.clock.isTimed ? ply.withClock(Int(left.rounded(.down))) : ply, after: parent)
        thinkTimes[id] = spent
        match.tip = id
        match.turnStarted = Date()
        let yours = moverWhite == match.youPlayWhite
        if !yours { match.botMoves += 1 }
        self.match = match
        go(to: id, animated: animated)
        switch match.opponent {
        case .person: localMovePlayed(id, yours: yours)
        case .bot: saveBotGame()
        }
        afterMatchMove(id)
    }

    /// Ends the game if the move did, or hands the turn on: a premove of
    /// yours plays, a bot thinks, a person moves from their own Mac.
    private func afterMatchMove(_ id: Int) {
        let fen = tree[id].fen
        let history = [tree[GameTree.root].fen] + tree.path(to: id).dropLast().map { tree[$0].fen }
        let home = boardPage
        Task {
            guard let info = try? await client.call("inspect", ["fen": fen, "before": "", "history": history], as: PositionInfo.self) else { return }
            onBoard(home) { handOn(after: id, info) }
        }
    }

    private func handOn(after id: Int, _ info: PositionInfo) {
        guard let match, match.isRunning, match.tip == id else { return }
        // A repetition depends on the game, not the position: not cached for the board.
        if info.status != "repetition" { positions[info.fen] = info }
        if let ending = Self.ending(of: info) { return finishMatch(winnerWhite: ending.winnerWhite, how: ending.how) }
        if info.whiteToMove == match.youPlayWhite { playPremove(in: info) } else if match.bot != nil { botTurn() }
    }

    /// How a position ends the game, if it does: who won (nil: a draw) and how.
    static func ending(of info: PositionInfo) -> (winnerWhite: Bool?, how: String)? {
        switch info.status {
        case "checkmate": (!info.whiteToMove, "checkmate")
        case "stalemate": (nil, "stalemate")
        case "insufficient": (nil, "insufficient material")
        case "repetition": (nil, "repetition")
        case "fifty": (nil, "the 50-move rule")
        default: nil
        }
    }

    /// Ends the game when the side to move runs out of time. A person's clock
    /// is claimed a moment late (flagClaimDelay); a paused game's clocks stand still.
    /// It watches the game's own board, so a game on a page you've left still flags.
    func watchFlag() {
        guard let started = match, started.clock.isTimed else { return }
        let id = started.id, home = boardPage
        Task {
            while true {
                let board = board(of: home)
                guard let match = board.match, match.id == id, match.isRunning else { return }
                let whiteToMove = board.tree.whiteToMove(match.tip)
                let theirs = match.bot == nil && whiteToMove != match.youPlayWhite
                if match.timeLeft(white: whiteToMove) - match.thinking() <= (theirs ? -Self.flagClaimDelay : 0) {
                    return onBoard(home) { flag(white: whiteToMove) }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func flag(white: Bool) {
        guard var flagged = match, flagged.isRunning else { return }
        flagged.setTimeLeft(0, white: white)
        match = flagged
        finishMatch(winnerWhite: !white, how: "time")
    }

    /// Records the result and keeps the game; Review copies it to Analyse (AppState+ReviewCopy).
    func finishMatch(winnerWhite: Bool?, how: String) {
        guard var match, match.isRunning else { return }
        let result = winnerWhite.map { $0 ? "1-0" : "0-1" } ?? "1/2-1/2"
        match.outcome = Self.outcome(result: result, winnerWhite: winnerWhite, how: how, match: match,
                                     whiteName: whiteName, blackName: blackName)
        self.match = match
        self.result = result
        tags["Result"] = result
        tags["Termination"] = match.outcome?.termination
        celebrateEnding(youWon: winnerWhite == match.youPlayWhite, mate: how == "checkmate")
        switch match.opponent {
        case .bot: recordBotGame()
        case .person: localGameEnded(how: how, winnerWhite: winnerWhite)
        }
    }

    private static func outcome(result: String, winnerWhite: Bool?, how: String, match: Match,
                                whiteName: String, blackName: String) -> Match.Outcome {
        guard let winnerWhite else {
            let summary = how == "agreement" ? "Draw agreed" : "Draw by \(how)"
            return Match.Outcome(result: result, termination: "Game drawn by \(how)", summary: summary)
        }
        let winner = winnerWhite ? whiteName : blackName
        let byWhat = how == "time" ? "on time" : "by \(how)"
        let youWon = winnerWhite == match.youPlayWhite
        return Match.Outcome(result: result, termination: "\(winner) won \(byWhat)",
                             summary: (youWon ? "You won" : "\(match.opponent.name) won") + " \(byWhat)")
    }

    /// A win throws confetti (with the rumble, which a mate brings on its
    /// own); any ending but a mate stamps how it ended: DRAW, RESIGNS, TIME.
    private func celebrateEnding(youWon: Bool, mate: Bool) {
        if youWon {
            throwConfetti(after: mate ? BrilliantCelebration.touchdown : 0)
            if !mate { Haptics.rumble(after: 0) }
        }
        if let ply = lastMove { celebrateGameEnd(after: ply) }
    }

    /// Your name in a game's tags: your chess.com name if you've given one.
    var playerName: String {
        UserDefaults.standard.string(forKey: "chesscomUser").flatMap { $0.isEmpty ? nil : $0 } ?? "You"
    }

    static let pgnDate: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd"
        return f
    }()
}

extension Ply {
    func withClock(_ seconds: Int) -> Ply {
        Ply(san: san, uci: uci, fen: fen, check: check, mate: mate, clock: seconds)
    }
}
