import SwiftUI

/// Playing a bot: pick one, then a real game on real clocks. The bot takes a
/// random time over each move (chess-engine picks it) and can lose on time;
/// when the game ends the review runs, so the analysis is all there after.
extension AppState {
    /// The bots, fetched once the engine is up.
    func loadBots() {
        Task { bots = (try? await client.call("bots", as: [BotLevel].self)) ?? [] }
    }

    var chosenBot: BotLevel? { bots.first { $0.id == botChoice } ?? bots.first }

    func openBotPicker() {
        if bots.isEmpty { loadBots() }
        if page == .puzzles { closePuzzles() }
        editingBoard = nil
        withAnimation(Theme.snap) { showBotPicker = true }
        turn(to: .play)
    }

    func closeBotPicker() { withAnimation(Theme.snap) { showBotPicker = false } }

    /// Starts a game against the chosen bot with the chosen clock and colour.
    func startMatch() {
        guard let bot = chosenBot else { return }
        let white = switch colourChoice {
        case .white: true
        case .black: false
        case .random: Bool.random()
        }
        newBoard()
        engineBeforeMatch = live.enabled
        if live.enabled { setEngine(false) }
        tags = matchTags(bot: bot, youPlayWhite: white)
        flipped = !white
        match = Match(bot: bot, youPlayWhite: white, clock: clockChoice, colourChoice: colourChoice)
        showBotPicker = false
        turn(to: .play)
        watchFlag()
        if !white { botTurn() }
    }

    func rematch() {
        guard let match else { return }
        botChoice = match.bot.id
        clockChoice = match.clock
        colourChoice = match.colourChoice
        startMatch()
    }

    func resign() {
        guard let match, match.isRunning else { return }
        finish(winnerWhite: !match.youPlayWhite, how: "resignation")
    }

    /// Whether it's your move in the running game, wherever the board is looking.
    var yourTurn: Bool {
        guard let match, match.isRunning else { return false }
        return tree.whiteToMove(match.tip) == match.youPlayWhite
    }

    /// Whether you may move a piece now: always outside a match; in one, only
    /// on your turn, from the game's last move.
    var matchAllowsMove: Bool {
        guard let match, match.isRunning else { return true }
        return current == match.tip && position?.whiteToMove == match.youPlayWhite
    }

    /// A move played from the game's last position, by you or the bot: it
    /// stops the mover's clock (adding the increment), stamps the clock on
    /// the move and hands the turn over. The board comes back to the game for
    /// it, even if you were looking at an earlier move.
    func commitMatchMove(_ ply: Ply, after parent: Int, animated: Bool = true) {
        guard var match, match.isRunning, parent == match.tip else { return }
        let moverWhite = tree.whiteToMove(parent)
        let spent = Date().timeIntervalSince(match.turnStarted)
        let left = match.timeLeft(white: moverWhite) - spent + Double(match.clock.increment)
        match.setTimeLeft(left, white: moverWhite)
        let id = tree.add(ply.withClock(Int(left.rounded(.down))), after: parent)
        thinkTimes[id] = spent
        match.tip = id
        match.turnStarted = Date()
        if moverWhite != match.youPlayWhite { match.botMoves += 1 }
        self.match = match
        go(to: id, animated: animated)
        afterMatchMove(id)
    }

    /// Ends the game if the move did, or gives the bot its turn.
    private func afterMatchMove(_ id: Int) {
        let fen = tree[id].fen
        Task {
            guard let info = try? await client.call("inspect", ["fen": fen, "before": ""], as: PositionInfo.self),
                  let match, match.isRunning, match.tip == id else { return }
            positions[fen] = info
            switch info.status {
            case "checkmate": finish(winnerWhite: !info.whiteToMove, how: "checkmate")
            case "stalemate": finish(winnerWhite: nil, how: "stalemate")
            case "insufficient": finish(winnerWhite: nil, how: "insufficient material")
            default: if info.whiteToMove != match.youPlayWhite { botTurn() } else { playPremove(in: info) }
            }
        }
    }

    /// Asks chess-engine for the bot's move, then lets its clock run for the
    /// think time it chose before playing it. A move that would land after
    /// the bot's flag falls is never played: the flag watcher ends the game.
    private func botTurn() {
        guard let match, match.isRunning else { return }
        let parent = match.tip
        let fen = tree[parent].fen
        let params: [String: Any] = ["fen": fen, "level": match.bot.id, "baseMs": Int(match.clock.base * 1000),
                                     "incrementMs": match.clock.increment * 1000, "moveNumber": match.botMoves + 1]
        let started = match.turnStarted
        Task {
            do {
                let answer = try await client.call("botMove", params, as: BotMove.self)
                let wait = started.addingTimeInterval(Double(answer.thinkMs) / 1000).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard self.match?.isRunning == true, self.match?.tip == parent else { return }
                let ply = try await client.call("play", ["fen": fen, "uci": answer.uci], as: Ply.self)
                commitMatchMove(ply, after: parent)
            } catch {
                notice = "The bot couldn't move: \(error.localizedDescription)"
            }
        }
    }

    /// Ends the game when the side to move runs out of time.
    private func watchFlag() {
        guard let id = match?.id else { return }
        Task {
            while let match, match.id == id, match.isRunning {
                let whiteToMove = tree.whiteToMove(match.tip)
                if match.timeLeft(white: whiteToMove) - Date().timeIntervalSince(match.turnStarted) <= 0 {
                    var flagged = match
                    flagged.setTimeLeft(0, white: whiteToMove)
                    self.match = flagged
                    finish(winnerWhite: !whiteToMove, how: "time")
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Records the result, gives the engine back and reviews the game.
    private func finish(winnerWhite: Bool?, how: String) {
        guard var match, match.isRunning else { return }
        let result = winnerWhite.map { $0 ? "1-0" : "0-1" } ?? "1/2-1/2"
        let youWon = winnerWhite == match.youPlayWhite
        let summary: String
        let termination: String
        if let winnerWhite {
            let winner = winnerWhite ? whiteName : blackName
            termination = how == "time" ? "\(winner) won on time" : "\(winner) won by \(how)"
            summary = (youWon ? "You won" : "\(match.bot.name) won") + (how == "time" ? " on time" : " by \(how)")
        } else {
            termination = "Game drawn by \(how)"
            summary = "Draw by \(how)"
        }
        match.outcome = Match.Outcome(result: result, termination: termination, summary: summary)
        self.match = match
        self.result = result
        tags["Result"] = result
        tags["Termination"] = termination
        if engineBeforeMatch { setEngine(true) }
        celebrateEnding(youWon: youWon, mate: how == "checkmate")
        recordBotGame()
        startReview()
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

    private func matchTags(bot: BotLevel, youPlayWhite: Bool) -> [String: String] {
        let you = UserDefaults.standard.string(forKey: "chesscomUser").flatMap { $0.isEmpty ? nil : $0 } ?? "You"
        let date = Self.pgnDate.string(from: Date())
        return [
            "Event": Self.botEvent, "Site": "Chess", "Date": date, "Result": "*",
            "White": youPlayWhite ? you : bot.name, "Black": youPlayWhite ? bot.name : you,
            youPlayWhite ? "BlackElo" : "WhiteElo": String(bot.rating),
            "TimeControl": clockChoice.tag,
        ]
    }

    private static let pgnDate: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd"
        return f
    }()

    /// Marks a game played here against a bot, so saving names it "vs <bot>".
    static let botEvent = "Bot game"
}

private extension Ply {
    func withClock(_ seconds: Int) -> Ply {
        Ply(san: san, uci: uci, fen: fen, check: check, mate: mate, clock: seconds)
    }
}
