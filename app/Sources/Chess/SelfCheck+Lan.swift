import Foundation

/// Local play: the rules worked out without a network, then a whole game
/// over real TCP on loopback, this app's board against a scripted second
/// app, with chess-engine checking the moves.
extension SelfCheck {
    static func lanRules() {
        let move = LanMessage.move(gameID: "g", number: 3, uci: "g1f3", clockLeft: 41.5)
        let decoded = try? JSONDecoder().decode(LanMessage.self, from: move.encodedLine().dropLast())
        check(decoded == move, "a network message reads back as it was sent")

        var buffer = LineBuffer()
        let bytes = LanMessage.ping.encodedLine() + move.encodedLine()
        let first = buffer.append(bytes.prefix(5)) ?? []
        let rest = buffer.append(bytes.dropFirst(5)) ?? []
        check(first.isEmpty && rest.count == 2, "messages split across reads come out whole: \(first.count) then \(rest.count)")

        check(MoveListMatch.compare(mine: ["e2e4"], theirs: ["e2e4", "e7e5"]) == .theyAreAhead(["e7e5"]), "their extra move is caught up")
        check(MoveListMatch.compare(mine: ["e2e4", "e7e5"], theirs: ["e2e4"]) == .weAreAhead, "a shorter list catches up from ours")
        check(MoveListMatch.compare(mine: ["e2e4", "e7e5"], theirs: ["e2e4", "c7c5"]) == .split, "lists that differ are a split")
        check(!AppState.onlyTheirs(.theyAreAhead(["e7e5", "g1f3"]), yourTurnNow: false), "two moves ahead (one of them ours) is a split")
        check(LanChallenge.mineStands(myID: "a", theirID: "b") && !LanChallenge.mineStands(myID: "b", theirID: "a"),
              "crossed challenges: exactly one stands")

        var match = Match(opponent: .person(LanPerson(id: "p", name: "P")), youPlayWhite: true,
                          clock: MatchClock(minutes: 1, increment: 0), colourChoice: .white)
        let start = Date()
        match.turnStarted = start
        match.pause(now: start.addingTimeInterval(5))
        check(abs(match.thinking(now: start.addingTimeInterval(65)) - 5) < 0.01, "a paused clock stands still")
        match.resume(now: start.addingTimeInterval(65))
        check(abs(match.thinking(now: start.addingTimeInterval(67)) - 7) < 0.01, "a resumed clock goes on from where it stopped")

        var session = LocalSession(record: LocalGameRecord(gameID: "g", opponent: LanPerson(id: "p", name: "P"), youPlayWhite: true,
                                                           clock: .untimed, whiteLeft: 0, blackLeft: 0),
                                   rowID: nil, present: false, awaySince: start)
        check(!session.canClaim(at: start.addingTimeInterval(30)) && session.canClaim(at: start.addingTimeInterval(61)),
              "a game can be claimed only after the other player has been gone a minute")
        session.present = true
        check(!session.canClaim(at: start.addingTimeInterval(600)), "a game can't be claimed while the other player is here")
    }

    /// Challenge, accept, moves both ways with clocks, a draw declined, the
    /// other app dropping off (pause) and coming back with a move we missed
    /// (catch-up), then their resignation, kept as "Won vs Bob".
    static func localGamePlaysOverTheNetwork() {
        let state = AppState.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-lan-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        let me = LanNetwork(id: "aaa-me", name: "Me", port: 0, discovery: false)
        let bob = LanNetwork(id: "zzz-bob", name: "Bob", port: 0, discovery: false)
        var heard: [LanMessage] = []
        bob.onMessage = { _, message in heard.append(message) }
        defer {
            bob.setVisible(false)
            me.setVisible(false)
            state.localSession = nil
            state.match = nil
            state.turn(to: .analyse)
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
        }
        guard state.client.start() || state.engineName != nil else { return check(false, "chess-engine runs for the network game") }
        AppState.lan = me
        state.wireLan()
        state.turn(to: .local)
        check(!state.isTiming && !state.canPick(Square.index("e2")) && state.isGamePage,
              "behind the lobby the board doesn't time, take moves or show the engine")
        me.setVisible(true)
        bob.setVisible(true)
        guard spin(until: { me.port != nil && bob.port != nil }), let port = me.port else { return check(false, "both apps listen") }
        bob.connect(host: "127.0.0.1", port: port)
        guard spin(until: { me.isConnected("zzz-bob") && bob.isConnected("aaa-me") }) else { return check(false, "the apps connect on loopback") }

        bob.send(.challenge(gameID: "g1", minutes: 1, increment: 0, challengerWhite: false), to: "aaa-me")
        guard spin(until: { state.incomingChallenges.count == 1 }), let challenge = state.incomingChallenges.first else {
            return check(false, "Bob's challenge arrives")
        }
        check(challenge.person.name == "Bob" && challenge.youPlayWhite, "the challenge names Bob and gives you white")
        state.acceptChallenge(challenge)
        check(spin(until: { heard.contains(.accept(gameID: "g1")) }), "Bob hears the accept")
        check(state.localGameRunning && state.match?.youPlayWhite == true && state.localSession?.rowID != nil,
              "accepting starts the game, saved from the start")

        guard let e4 = engine(state, "play", ["fen": AppState.startFen, "uci": "e2e4"]) else { return check(false, "chess-engine plays e2e4") }
        state.commitMatchMove(e4, after: GameTree.root)
        check(spin(until: { heard.contains { if case .move(_, 1, "e2e4", _) = $0 { true } else { false } } }), "your move reaches Bob")

        state.turn(to: .analyse)
        let analysed = state.tree.mainline.count
        bob.send(.move(gameID: "g1", number: 2, uci: "e7e5", clockLeft: 55), to: "aaa-me")
        check(spin(until: { state.board(of: .local).tree.mainline.count == 2 }) && state.tree.mainline.count == analysed,
              "on Analyse, Bob's move lands on Local's board and Analyse's is left alone")
        state.turn(to: .local)
        check(state.tree.mainline.count == 2, "Bob's move is on the board back on Local")
        check(state.match?.blackLeft == 55, "Bob's clock is his own reading: \(state.match?.blackLeft ?? -1)")
        bob.send(.move(gameID: "g1", number: 2, uci: "e7e5", clockLeft: 55), to: "aaa-me")
        bob.send(.drawOffer(gameID: "g1", number: 2), to: "aaa-me")
        check(spin(until: { state.localSession?.drawOffer == .byThem }), "Bob's draw offer shows")
        check(state.tree.mainline.count == 2, "a move sent twice is played once")
        state.answerDraw(accept: false)
        check(spin(until: { heard.contains(.drawAnswer(gameID: "g1", accepted: false)) }), "Bob hears the draw declined")

        let whiteBefore = state.match?.whiteLeft ?? 0
        state.giveTime(60)
        check(spin(until: { heard.contains(.giveTime(gameID: "g1", seconds: 60)) }) && state.match?.blackLeft == 115,
              "giving Bob a minute adds it to his clock here and tells his app: \(state.match?.blackLeft ?? -1)")
        bob.send(.giveTime(gameID: "g1", seconds: 120), to: "aaa-me")
        bob.send(.giveTime(gameID: "g1", seconds: 3600), to: "aaa-me")
        check(spin(until: { state.match?.whiteLeft == whiteBefore + 120 }) && state.notice?.contains("2 minutes") == true,
              "two minutes from Bob land on your clock: \((state.match?.whiteLeft ?? 0) - whiteBefore)")
        _ = spin(until: { false }, seconds: 0.3)
        check(state.match?.whiteLeft == whiteBefore + 120, "a gift the app doesn't offer (an hour) is ignored")

        guard let tip = state.match?.tip, let nf3 = engine(state, "play", ["fen": state.tree[tip].fen, "uci": "g1f3"]) else {
            return check(false, "chess-engine plays g1f3")
        }
        state.commitMatchMove(nf3, after: tip)
        _ = spin(until: { heard.contains { if case .move(_, 3, _, _) = $0 { true } else { false } } })
        bob.setVisible(false)
        check(spin(until: { state.match?.isPaused == true && state.localSession?.present == false }),
              "Bob dropping off pauses the game")

        bob.setVisible(true)
        bob.connect(host: "127.0.0.1", port: port)
        check(spin(until: { heard.contains { if case .sync = $0 { true } else { false } } }), "coming back, Bob gets our game")
        bob.send(.sync(LanSync(gameID: "g1", moves: ["e2e4", "e7e5", "g1f3", "b8c6"], whiteLeft: 50, blackLeft: 50,
                               result: nil, how: nil)), to: "aaa-me")
        check(spin(until: { state.tree.mainline.count == 4 && state.match?.isPaused == false }),
              "Bob's move we missed is caught up and the clocks go again: \(state.tree.mainline.count) moves")

        bob.send(.resign(gameID: "g1"), to: "aaa-me")
        check(spin(until: { state.match?.outcome != nil }), "Bob's resignation ends the game")
        check(state.match?.outcome?.summary == "You won by resignation", "you won: \(state.match?.outcome?.summary ?? "-")")
        let kept = state.localGames.first { $0.id == state.localSession?.rowID }
        check(kept?.title == "Won vs Bob" && kept?.result == "1-0" && kept?.moves == 4,
              "the game is kept as Won vs Bob: \(kept.map { "\($0.title) \($0.result) \($0.moves)" } ?? "none")")
    }

    /// Runs the main run loop (network callbacks and tasks) until `done` or a few seconds pass.
    static func spin(until done: () -> Bool, seconds: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() {
            if Date() > deadline { return false }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        return true
    }

    static func engine(_ state: AppState, _ method: String, _ params: [String: Any]) -> Ply? {
        var answer: Ply?
        var finished = false
        Task {
            answer = try? await state.client.call(method, params, as: Ply.self)
            finished = true
        }
        _ = spin(until: { finished })
        return answer
    }
}
