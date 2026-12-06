import Foundation

/// A bot game is kept from its first move, not only when it ends: its row
/// on Play's list is written after every move with the clocks, so quitting
/// and coming back picks it up. On your move your clock ran on while the app
/// was closed (you may have lost on time); on the bot's move its clock waited,
/// and it thinks again.
extension AppState {
    /// The running bot game's clocks and who's who, for the save.
    var botRecordNow: BotGameRecord? {
        guard let match, match.isRunning, let bot = match.bot else { return nil }
        return BotGameRecord(bot: bot, youPlayWhite: match.youPlayWhite, clock: match.clock, colourChoice: match.colourChoice,
                             whiteLeft: match.whiteLeft, blackLeft: match.blackLeft, turnStarted: match.turnStarted,
                             botMoves: match.botMoves)
    }

    /// Writes the running bot game to its row on Play's list (making the row on the first save).
    func saveBotGame() {
        guard let match, match.isRunning, match.bot != nil else { return }
        do {
            historyID = try store.save(snapshot, title: "vs \(match.opponent.name)", moves: tree.mainline.count,
                                       id: historyID, kind: .bot)
        } catch {
            notice = error.localizedDescription
        }
        refreshSaved()
    }

    /// At launch: a bot game left unfinished comes back onto Play's board.
    func resumeUnfinishedBotGame() {
        guard role == .window, match(on: .play)?.isRunning != true,
              let row = botGames.first(where: { $0.result == "*" }) else { return }
        onBoard(.play) { resumeBotGame(row) }
    }

    /// Puts an unfinished bot game back on the shown board and plays on.
    func resumeBotGame(_ row: SavedGameRow) {
        guard let record = loadHistory(row)?.bot else { return }
        var resumed = Match(opponent: .bot(record.bot), youPlayWhite: record.youPlayWhite, clock: record.clock,
                            colourChoice: record.colourChoice)
        resumed.whiteLeft = record.whiteLeft
        resumed.blackLeft = record.blackLeft
        resumed.botMoves = record.botMoves
        resumed.tip = tree.mainline.last ?? GameTree.root
        let yours = tree.whiteToMove(resumed.tip) == record.youPlayWhite
        // Yours ran on while the app was closed; the bot's waited and starts again.
        resumed.turnStarted = yours ? record.turnStarted : Date()
        flipped = !record.youPlayWhite
        match = resumed
        go(to: resumed.tip, animated: false)
        watchFlag()
        if !yours { botTurn() }
    }
}
