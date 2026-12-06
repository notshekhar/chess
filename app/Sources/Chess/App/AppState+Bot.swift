import SwiftUI

/// Playing a bot: pick one, then a real game on real clocks (AppState+Match).
/// The bot takes a random time over each move (chess-engine picks it) and
/// can lose on time.
extension AppState {
    /// The bots, fetched once the engine is up.
    func loadBots() {
        Task { bots = (try? await client.call("bots", as: [BotLevel].self)) ?? [] }
    }

    var chosenBot: BotLevel? { bots.first { $0.id == botChoice } ?? bots.first }

    func openBotPicker() {
        if bots.isEmpty { loadBots() }
        editingBoard = nil
        withAnimation(Theme.snap) { showBotPicker = true }
        turn(to: .play)
    }

    func closeBotPicker() { withAnimation(Theme.snap) { showBotPicker = false } }

    /// Starts a game against the chosen bot with the chosen clock and colour.
    func startMatch() {
        guard let bot = chosenBot, match(on: .play)?.isRunning != true else { return }
        let white = colourChoice.resolved()
        turn(to: .play)
        beginMatch(Match(opponent: .bot(bot), youPlayWhite: white, clock: clockChoice, colourChoice: colourChoice),
                   tags: botTags(bot: bot, youPlayWhite: white))
        saveBotGame()
        showBotPicker = false
        if !white { botTurn() }
    }

    func rematch() {
        guard let match else { return }
        guard let bot = match.bot else { return rematchLocalGame() }
        botChoice = bot.id
        clockChoice = match.clock
        colourChoice = match.colourChoice
        startMatch()
    }

    /// Asks chess-engine for the bot's move, then lets its clock run for the
    /// think time it chose before playing it. A move that would land after
    /// the bot's flag falls is never played: the flag watcher ends the game.
    func botTurn() {
        guard let match, match.isRunning, let bot = match.bot else { return }
        let parent = match.tip
        let fen = tree[parent].fen
        let params: [String: Any] = ["fen": fen, "level": bot.id, "baseMs": Int(match.clock.base * 1000),
                                     "incrementMs": match.clock.increment * 1000, "moveNumber": match.botMoves + 1]
        let started = match.turnStarted
        Task {
            do {
                let answer = try await client.call("botMove", params, as: BotMove.self)
                let wait = started.addingTimeInterval(Double(answer.thinkMs) / 1000).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard stillWaiting(on: parent) else { return }
                let ply = try await client.call("play", ["fen": fen, "uci": answer.uci], as: Ply.self)
                // Played on Play's board, even if you're looking at another page.
                onBoard(.play) { if stillWaiting(on: parent) { commitMatchMove(ply, after: parent) } }
            } catch {
                notice = "The bot couldn't move: \(error.localizedDescription)"
            }
        }
    }

    /// Offers the bot a draw; it takes it only when the position is level
    /// (bot.AcceptsDraw in chess-engine), and an offer stands for one move.
    func offerDrawToBot() {
        guard let match, match.isRunning, match.bot != nil, match.drawOfferedAt != match.tip else { return }
        self.match?.drawOfferedAt = match.tip
        let fen = tree[match.tip].fen, tip = match.tip, name = match.opponent.name
        Task {
            let answer = try? await client.call("botDraw", ["fen": fen], as: BotDrawAnswer.self)
            onBoard(.play) {
                // The bot moved meanwhile: that answered it, as on the sites.
                guard self.match?.isRunning == true, self.match?.tip == tip else { return }
                if answer?.accepts == true {
                    finishMatch(winnerWhite: nil, how: "agreement")
                } else {
                    notice = "\(name) declines the draw."
                }
            }
        }
    }

    /// Play's game is still running and still at the move the bot is answering.
    private func stillWaiting(on parent: Int) -> Bool {
        guard let game = match(on: .play) else { return false }
        return game.isRunning && game.tip == parent
    }

    private func botTags(bot: BotLevel, youPlayWhite: Bool) -> [String: String] {
        [
            "Event": Self.botEvent, "Site": "Chess", "Date": Self.pgnDate.string(from: Date()), "Result": "*",
            "White": youPlayWhite ? playerName : bot.name, "Black": youPlayWhite ? bot.name : playerName,
            youPlayWhite ? "BlackElo" : "WhiteElo": String(bot.rating),
            "TimeControl": clockChoice.tag,
        ]
    }

    /// Marks a game played here against a bot, so saving names it "vs <bot>".
    static let botEvent = "Bot game"
}

extension PlayColour {
    /// White or black, a random pick for random.
    func resolved() -> Bool {
        switch self {
        case .white: true
        case .black: false
        case .random: Bool.random()
        }
    }
}
