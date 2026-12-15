import Foundation

/// A local game in play: your moves go to the other app, theirs are checked
/// by chess-engine before they reach the board, and draws, resignations,
/// aborts and flags are agreed over the network. The game is saved after
/// every move, so it survives the app quitting (AppState+LanResume).
extension AppState {
    /// Moves made so far in the running game.
    private var movesPlayed: Int {
        guard let match else { return 0 }
        return tree[match.tip].depth
    }

    private var opponentID: String? { localSession?.record.opponent.id }
    var opponentName: String { localSession?.record.opponent.name ?? "Your opponent" }

    func sendToOpponent(_ message: LanMessage) {
        guard let opponentID else { return }
        lan.send(message, to: opponentID)
    }

    // MARK: Moves

    /// After any move of the local game: it's saved at once, then yours goes
    /// to the other app (saved first, so a move of yours the other app has
    /// was always kept here); either answers a draw offer: no.
    func localMovePlayed(_ id: Int, yours: Bool) {
        localSession?.drawOffer = nil
        saveLocalGame()
        if yours, let session = localSession, let ply = tree[id].ply, let match {
            let left = match.clock.isTimed ? match.timeLeft(white: tree.isWhiteMove(id)) : nil
            sendToOpponent(.move(gameID: session.record.gameID, number: tree[id].depth, uci: ply.uci, clockLeft: left))
        }
    }

    /// Their move: checked by chess-engine, then played. One already here
    /// (sent again after a reconnect) is ignored; one out of step gets our
    /// game sent back, to catch up from.
    private func receivedMove(number: Int, uci: String, clockLeft: Double?) {
        guard let match, match.isRunning, localSession?.split == false else { return }
        if number <= movesPlayed { return }
        guard number == movesPlayed + 1, !match.isPaused, !yourTurn else { return sendLocalSync() }
        let parent = match.tip
        let fen = tree[parent].fen
        Task {
            do {
                let ply = try await client.call("play", ["fen": fen, "uci": uci], as: Ply.self)
                onBoard(.local) { if self.match?.tip == parent { commitMatchMove(ply, after: parent, clockLeft: clockLeft) } }
            } catch {
                onBoard(.local) { gamesSplit("\(opponentName)'s app sent a move that isn't legal here.") }
            }
        }
    }

    /// The two games can't be put together: the game stops, and only Abort is left.
    func gamesSplit(_ why: String) {
        localSession?.split = true
        match?.pause()
        notice = why
    }

    // MARK: Draws

    func offerDraw() {
        guard localGameRunning, localSession?.present == true, localSession?.drawOffer == nil,
              let gameID = localSession?.record.gameID else { return }
        localSession?.drawOffer = .byYou
        sendToOpponent(.drawOffer(gameID: gameID, number: movesPlayed))
    }

    func answerDraw(accept: Bool) {
        guard localSession?.drawOffer == .byThem, let gameID = localSession?.record.gameID else { return }
        localSession?.drawOffer = nil
        sendToOpponent(.drawAnswer(gameID: gameID, accepted: accept))
        if accept { finishMatch(winnerWhite: nil, how: "agreement") }
    }

    private func drawAnswered(_ accepted: Bool) {
        guard localSession?.drawOffer == .byYou else { return }
        localSession?.drawOffer = nil
        if accepted {
            finishMatch(winnerWhite: nil, how: "agreement")
        } else {
            notice = "\(opponentName) declined the draw."
        }
    }

    // MARK: Endings

    func resignLocalGame() {
        guard localGameRunning, let match, let gameID = localSession?.record.gameID else { return }
        sendToOpponent(.resign(gameID: gameID))
        finishMatch(winnerWhite: !match.youPlayWhite, how: "resignation")
    }

    /// Abort ends a game with no result, before both sides have moved.
    var canAbortLocalGame: Bool {
        localSession != nil && match?.isRunning == true && (movesPlayed < 2 || localSession?.split == true)
    }

    func abortLocalGame() {
        guard canAbortLocalGame, let gameID = localSession?.record.gameID else { return }
        sendToOpponent(.abort(gameID: gameID))
        endAborted(by: nil)
    }

    /// No result is kept: the game's row goes, and the page goes back to the people on the network.
    private func endAborted(by name: String?) {
        guard let session = localSession, match?.isRunning == true else { return }
        if let row = session.rowID { try? store.delete(row) }
        localSession = nil
        historyID = nil
        match = nil
        lan.busy = false
        refreshSaved()
        notice = name.map { "\($0) aborted the game." } ?? "Game aborted."
    }

    /// You won because the other player left and didn't come back.
    func claimLocalWin() {
        guard localGameRunning, let match, localSession?.canClaim() == true else { return }
        self.match?.resume()
        finishMatch(winnerWhite: match.youPlayWhite, how: "abandonment")
    }

    private func flagged(loserWhite: Bool) {
        guard var match, match.isRunning else { return }
        match.setTimeLeft(0, white: loserWhite)
        self.match = match
        finishMatch(winnerWhite: !loserWhite, how: "time")
    }

    /// Called as any local game ends (AppState+Match): a flag is told to the
    /// other app (the rest it decides or was told), and the kept game is named
    /// by how it went: "Won vs Rahul".
    func localGameEnded(how: String, winnerWhite: Bool?) {
        guard let session = localSession else { return }
        if how == "time", let winnerWhite {
            sendToOpponent(.flag(gameID: session.record.gameID, loserWhite: !winnerWhite))
        }
        localSession?.drawOffer = nil
        localSession?.endedHow = how
        lan.busy = false
        saveLocalGame(title: Self.historyTitle(match?.outcome?.summary ?? "", opponent: session.record.opponent.name))
    }

    /// From a finished local game back to the people on this network; the
    /// game stays on the board to look at.
    func closeLocalGame() {
        guard match?.isRunning != true else { return }
        localSession = nil
        present(LoadedGame(tags: [:], startFen: Self.startFen, plies: [], result: "*"))
    }

    /// A finished local game opens on Local, unless one is being played there.
    func openLocalGame(_ row: SavedGameRow) {
        guard !localGameRunning else { return notice = "Finish the game on Local first." }
        localSession = nil
        openHistory(row, on: .local)
    }

    /// The same person again, colours swapped, same clock.
    func rematchLocalGame() {
        guard let session = localSession, match?.isRunning != true else { return }
        challenge(session.record.opponent, clock: session.record.clock, youPlayWhite: !session.record.youPlayWhite)
    }

    // MARK: Messages about the game

    /// A message about a game: for the one on the board, acted on; a sync for
    /// one put aside is answered (AppState+LanResume).
    func receivedGameMessage(_ message: LanMessage, from id: String) {
        guard let session = localSession, message.gameID == session.record.gameID, id == session.record.opponent.id else {
            if case .sync(let sync) = message { syncForGameAside(sync, from: id) }
            return
        }
        switch message {
        case .move(_, let number, let uci, let clockLeft):
            receivedMove(number: number, uci: uci, clockLeft: clockLeft)
        case .drawOffer(_, let number):
            if localGameRunning, number == movesPlayed { localSession?.drawOffer = .byThem }
        case .drawAnswer(_, let accepted):
            drawAnswered(accepted)
        case .giveTime(_, let seconds):
            receivedTime(seconds)
        case .resign:
            if let match { finishMatch(winnerWhite: match.youPlayWhite, how: "resignation") }
        case .abort:
            endAborted(by: session.record.opponent.name)
        case .flag(_, let loserWhite):
            flagged(loserWhite: loserWhite)
        case .away:
            opponentLeft()
        case .sync(let sync):
            receivedSync(sync)
        default:
            break
        }
    }

    // MARK: Saving

    /// Writes the local game to its row (making the row the first time),
    /// with the clocks as they stand now.
    func saveLocalGame(title: String? = nil) {
        guard let session = localSession else { return }
        let name = title ?? localGames.first { $0.id == session.rowID }?.title ?? "vs \(session.record.opponent.name)"
        do {
            let id = try store.save(snapshot, title: name, moves: tree.mainline.count, id: session.rowID, kind: .local)
            localSession?.rowID = id
            historyID = id
            refreshSaved()
        } catch {
            notice = error.localizedDescription
        }
    }

    /// The local record with the clocks as they read now (the side to move's
    /// thinking taken off), for a save; else a kept game's own record.
    var localRecordNow: LocalGameRecord? {
        guard var record = localSession?.record else { return keptLocalRecord }
        if let match, case .person = match.opponent {
            let whiteToMove = tree.whiteToMove(match.tip)
            let thinking = match.isRunning ? match.thinking() : 0
            record.whiteLeft = match.timeLeft(white: true) - (whiteToMove ? thinking : 0)
            record.blackLeft = match.timeLeft(white: false) - (whiteToMove ? 0 : thinking)
        }
        return record
    }
}
