import Foundation

/// A local game outlives the connection and the app: when the other player
/// drops off (quit, sleep, Wi-Fi) both clocks stop; when both are back the
/// apps swap their games (`sync`), the one behind catches up, and play
/// goes on. A game put aside waits in the Local page until you resume it.
extension AppState {
    /// A game saved with its record, for the list of games to resume.
    struct UnfinishedLocalGame: Identifiable {
        let row: SavedGameRow
        let record: LocalGameRecord
        var id: Int64 { row.id }
    }

    /// Local games still waiting for a result, but the one on the board.
    var unfinishedLocalGames: [UnfinishedLocalGame] {
        localGames.filter { $0.result == "*" && $0.id != localSession?.rowID }.compactMap { row in
            ((try? store.load(row.id)) ?? nil)?.local.map { UnfinishedLocalGame(row: row, record: $0) }
        }
    }

    // MARK: Coming and going

    /// The other app's link came or went. Coming, it gets our game; their
    /// sync back is what starts the clocks. Going, the game pauses.
    func localLinkChanged(_ id: String, up: Bool) {
        guard let session = localSession, session.record.opponent.id == id else { return }
        if up {
            localSession?.record.lastAddress = lan.address(of: id) ?? session.record.lastAddress
            sendLocalSync()
        } else {
            opponentLeft()
        }
    }

    /// Both clocks stop until the other player is back.
    func opponentLeft() {
        guard localSession?.present == true else { return }
        localSession?.present = false
        localSession?.awaySince = Date()
        localSession?.drawOffer = nil
        if match?.isRunning == true {
            match?.pause()
            saveLocalGame()
        }
    }

    /// Our whole game, for the other app to catch up from.
    func sendLocalSync() {
        guard let session = localSession, let record = localRecordNow else { return }
        let moves = tree.path(to: match?.tip ?? tree.mainline.last ?? GameTree.root).compactMap { tree[$0].ply?.uci }
        let over = match?.isRunning == false
        lan.send(.sync(LanSync(gameID: session.record.gameID, moves: moves, whiteLeft: record.whiteLeft,
                               blackLeft: record.blackLeft, result: over ? result : nil, how: over ? session.endedHow : nil)),
                 to: session.record.opponent.id)
    }

    /// Their game: an ending we missed is taken; moves we missed are played;
    /// then the clocks start again. Games that went different ways stop.
    func receivedSync(_ theirs: LanSync) {
        guard let match, localSession?.catchingUp == false else { return }
        guard match.isRunning else {
            // We know it ended; they may not: tell them.
            if theirs.result == nil { sendLocalSync() }
            return
        }
        let mine = tree.path(to: match.tip).compactMap { tree[$0].ply?.uci }
        let compared = MoveListMatch.compare(mine: mine, theirs: theirs.moves)
        if compared == .split || !Self.onlyTheirs(compared, yourTurnNow: yourTurn) {
            return gamesSplit("The two games don't match any more.")
        }
        let wasAway = localSession?.present == false
        localSession?.present = true
        localSession?.awaySince = nil
        self.match?.resume()
        if case .theyAreAhead(let extra) = compared {
            catchUp(extra, then: theirs)
        } else if let result = theirs.result {
            adoptEnding(result: result, how: theirs.how)
        }
        // They may be behind; ours goes back so they catch up and resume too.
        if compared == .weAreAhead || wasAway { sendLocalSync() }
    }

    /// They can be ahead by their own one move at most: ours are saved before
    /// they're sent, so a move of ours they have and we don't can't happen.
    static func onlyTheirs(_ compared: MoveListMatch, yourTurnNow: Bool) -> Bool {
        guard case .theyAreAhead(let extra) = compared else { return true }
        return extra.count == 1 && !yourTurnNow
    }

    /// Plays the moves they have and we don't, each checked by chess-engine,
    /// then takes their clocks and any ending they reached.
    private func catchUp(_ moves: [String], then theirs: LanSync) {
        localSession?.catchingUp = true
        Task {
            defer { localSession?.catchingUp = false }
            for uci in moves {
                let board = board(of: .local)
                guard let match = board.match, match.isRunning else { return }
                let parent = match.tip
                guard let ply = try? await client.call("play", ["fen": board.tree[parent].fen, "uci": uci], as: Ply.self) else {
                    return onBoard(.local) {
                        gamesSplit("\(localSession?.record.opponent.name ?? "The other")'s game has a move that isn't legal here.")
                    }
                }
                onBoard(.local) { commitMatchMove(ply, after: parent, animated: moves.count == 1) }
            }
            onBoard(.local) { adoptClocks(of: theirs) }
        }
    }

    private func adoptEnding(result: String, how: String?) {
        let winner: Bool? = result == "1-0" ? true : result == "0-1" ? false : nil
        finishMatch(winnerWhite: winner, how: how ?? "agreement")
    }

    /// A sync for a game not on the board: kept aside, it waits for Resume;
    /// one we no longer have (aborted here) is aborted there too.
    func syncForGameAside(_ theirs: LanSync, from id: String) {
        let known = localGames.contains { row in ((try? store.load(row.id)) ?? nil)?.local?.gameID == theirs.gameID }
        if !known { lan.send(.abort(gameID: theirs.gameID), to: id) }
    }

    // MARK: Putting aside and picking up

    private func adoptClocks(of theirs: LanSync) {
        match?.whiteLeft = theirs.whiteLeft
        match?.blackLeft = theirs.blackLeft
        match?.turnStarted = Date()
        if let result = theirs.result { adoptEnding(result: result, how: theirs.how) }
        saveLocalGame()
    }

    /// Picks a saved local game up again: its board, its clocks (stopped),
    /// and a sync to the other app if it's there; play goes on when its comes back.
    func resumeLocalGame(_ game: UnfinishedLocalGame) {
        guard !localGameRunning else { return }
        localSession = nil
        openHistory(game.row, on: .local)
        let record = game.record
        var resumed = Match(opponent: .person(record.opponent), youPlayWhite: record.youPlayWhite, clock: record.clock,
                            colourChoice: record.youPlayWhite ? .white : .black)
        resumed.whiteLeft = record.whiteLeft
        resumed.blackLeft = record.blackLeft
        resumed.tip = tree.gameEnd ?? tree.mainline.last ?? GameTree.root
        resumed.pause()
        flipped = !record.youPlayWhite
        match = resumed
        localSession = LocalSession(record: record, rowID: game.row.id, present: false, awaySince: Date())
        lan.busy = true
        go(to: resumed.tip, animated: false)
        watchFlag()
        if lan.isConnected(record.opponent.id) {
            sendLocalSync()
        } else {
            lan.reach(record.opponent.id, lastAddress: record.lastAddress)
        }
    }
}
