import Foundation

/// `Chess --selfcheck`: the app's own logic (FEN placement, piece identity
/// across moves, the game tree, the move list's rows), checked without a window.
@MainActor
enum SelfCheck {
    private static var failures = 0

    static func run() -> Int32 {
        placementReadsFEN()
        premovesFollowLichess()
        premovesChain()
        dropsLandAtOnce()
        timeControlsRead()
        trackerSlidesAndCaptures()
        trackerCastles()
        treeBranches()
        moveRowsSplitAtVariations()
        scoresRead()
        newTreeResetsCurrent()
        lookingBackKeepsTheGameLive()
        liveClocksRunBetweenMoves()
        liveGamesKeepTheirMainline()
        endingsStampTheLastMove()
        pagesFollowWhatYouOpen()
        menuAppStandsApart()
        aFinishedReviewReachesTheOtherBoard()
        pagesKeepTheirOwnBoards()
        oldReviewsAreRedone()
        bookMovesFollowTheSetting()
        capturesCount()
        soundsFollowTheSite()
        flightsFollowTheSite()
        savedGamesRoundTrip()
        puzzlesKeepScore()
        appearanceSetsWork()
        finishedSearchesAreReused()
        searchesAreSharedAcrossGames()
        goingDeeperKeepsTheLines()
        depthsFollowTheSettings()
        enginePicksFollowTheSettings()
        lanRules()
        localGamePlaysOverTheNetwork()
        updaterInstallsReleases()
        print(failures == 0 ? "selfcheck: ok" : "selfcheck: \(failures) failed")
        return failures == 0 ? 0 : 1
    }

    static func check(_ ok: Bool, _ what: String) {
        if !ok {
            failures += 1
            print("FAIL \(what)")
        }
    }

    private static func ply(_ uci: String, _ fen: String) -> Ply {
        Ply(san: uci, uci: uci, fen: fen, check: false, mate: false, clock: -1)
    }

    static func timeControlsRead() {
        let blitz = TimeControl(tag: "180+2"), classical = TimeControl(tag: "40/7200+0:1800+30"), daily = TimeControl(tag: "1/259200")
        check(blitz.base == 180 && blitz.increment == 2, "blitz time control")
        check(classical.base == 7200 && classical.increment == 0, "FIDE classical periods read as the first period")
        check(daily.base == nil, "a daily game has no clock")
    }

    /// Premoves queue up: each is made on the board the last one left, so a
    /// premoved piece can be premoved again, and castling brings the rook.
    static func premovesChain() {
        let start = placement(of: AppState.startFen)
        let sq = Square.index
        let pushed = Premove.apply([Premove(from: sq("e2"), to: sq("e4")), Premove(from: sq("e4"), to: sq("e5"))], to: start, white: true)
        check(pushed[sq("e5")] == "wP" && pushed[sq("e2")] == nil && pushed[sq("e4")] == nil, "a premoved pawn premoves on")
        var open = start
        for name in ["f1", "g1"] { open[sq(name)] = nil }
        let castled = Premove.apply([Premove(from: sq("e1"), to: sq("g1"))], to: open, white: true)
        check(castled[sq("g1")] == "wK" && castled[sq("f1")] == "wR" && castled[sq("h1")] == nil, "a premoved castle brings the rook")

        let state = AppState.shared
        state.tree = GameTree(startFen: AppState.startFen)
        let fen = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"
        let e4 = state.tree.add(ply("e2e4", fen), after: GameTree.root)
        state.positions[fen] = PositionInfo(fen: fen, turn: "b", legal: [], check: false, status: "", threat: nil)
        var match = Match(opponent: .bot(BotLevel(id: "b", name: "Bot", rating: 1000, blurb: "")), youPlayWhite: true,
                          clock: MatchClock(minutes: 1, increment: 0), colourChoice: .white)
        match.tip = e4
        state.match = match
        state.current = e4
        state.tracker.update(to: placement(of: fen))
        state.attempt(from: sq("g1"), to: sq("f3"), dragged: true)
        check(state.canPremove(sq("f3")) && !state.canPremove(sq("g1")), "the premoved knight can be picked up where it went")
        state.attempt(from: sq("f3"), to: sq("g5"), dragged: true)
        check(state.premoves.count == 2 && state.tracker.pieces.contains { $0.square == sq("g5") && $0.code == "wN" },
              "a follow-up premove queues and is drawn: \(state.premoves)")
        state.cancelPremove()
        check(state.premoves.isEmpty && state.tracker.pieces.contains { $0.square == sq("g1") }, "cancelling puts the pieces back")
        state.match = nil
        state.positions[fen] = nil
        state.tree = GameTree(startFen: AppState.startFen)
    }

    /// Go deeper restarts Stockfish at depth 1: the depth-18 lines stay on
    /// screen until the new search is deeper, then it takes over.
    static func goingDeeperKeepsTheLines() {
        let line = LiveLine(rank: 1, cp: 30, mate: 0, pv: ["e2e4"], san: ["e4"])
        func at(_ depth: Int, done: Bool = false, fen: String = "start") -> Analysis {
            Analysis(fen: fen, depth: depth, nodes: 0, nps: 0, done: done, lines: [line, line, line])
        }
        let shown = at(18, done: true)
        check(LiveState.holds(shown, against: at(3)) && LiveState.holds(shown, against: at(17)), "a restarted search doesn't replace deeper lines")
        check(!LiveState.holds(shown, against: at(19)) && !LiveState.holds(shown, against: at(3, fen: "other")),
              "a deeper search, or another position, takes over")
        var otherEngine = at(3)
        otherEngine.engine = "sf-preview"
        check(!LiveState.holds(shown, against: otherEngine), "another engine's search takes over at once")
    }

    static func placementReadsFEN() {
        let p = placement(of: AppState.startFen)
        check(p.count == 32 && p[Square.index("e1")] == "wK" && p[Square.index("d8")] == "bQ", "start placement")
        check(Square.name(Square.index("g7")) == "g7", "square names round-trip")
    }

    static func trackerSlidesAndCaptures() {
        var t = PieceTracker()
        t.update(to: placement(of: "4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1"))
        let pawn = t.pieces.first { $0.code == "wP" }!.id
        let longest = t.update(to: placement(of: "4k3/8/8/3P4/8/8/8/4K3 b - - 0 1"))
        let moved = t.pieces.first { $0.code == "wP" }
        check(moved?.id == pawn && moved?.square == Square.index("d5") && longest == 1, "exd5 slides the same pawn")
        check(!t.pieces.contains { $0.code == "bP" }, "captured pawn removed")
    }

    static func trackerCastles() {
        var t = PieceTracker()
        t.update(to: placement(of: "4k3/8/8/8/8/8/8/4K2R w K - 0 1"))
        let rook = t.pieces.first { $0.code == "wR" }!.id
        t.update(to: placement(of: "4k3/8/8/8/8/8/8/5RK1 b - - 0 1"))
        check(t.pieces.first { $0.code == "wR" }?.id == rook, "castling keeps the rook's identity")
    }

    static func treeBranches() {
        var tree = GameTree(startFen: AppState.startFen)
        let e4 = tree.add(ply("e2e4", "a"), after: GameTree.root)
        let e5 = tree.add(ply("e7e5", "b"), after: e4)
        let c5 = tree.add(ply("c7c5", "c"), after: e4)
        check(tree.add(ply("e7e5", "b"), after: e4) == e5, "same move reuses its node")
        check(tree.mainline == [e4, e5], "mainline follows first children")
        check(tree.path(to: c5) == [e4, c5], "path to a variation")
        check(tree.moveNumber(e4) == 1 && tree.moveNumber(c5) == 1 && !tree.isWhiteMove(c5), "move numbers")
        let black = GameTree(startFen: "4k3/8/8/8/8/8/8/4K3 b - - 0 7")
        check(!black.whiteStarts, "black to move at the root")
    }

    static func moveRowsSplitAtVariations() {
        var tree = GameTree(startFen: AppState.startFen)
        let e4 = tree.add(ply("e2e4", "a"), after: GameTree.root)
        let e5 = tree.add(ply("e7e5", "b"), after: e4)
        let c5 = tree.add(ply("c7c5", "c"), after: e4)
        _ = tree.add(ply("g1f3", "d"), after: e5)
        let rows = MoveRow.build(tree).map(\.id)
        check(rows == ["p1-\(e4)-\(e5)", "v\(c5)", "p2-\(e5 + 2)--1"], "rows: \(rows)")
    }

    /// Looking at an earlier move in a running bot game: the clocks stay live
    /// and the turn is still the game's, not the shown position's.
    /// A followed live game's side to move ticks down from when its
    /// opponent's move arrived; looking back shows the clocks as they were.
    static func liveClocksRunBetweenMoves() {
        let state = AppState.shared
        let fen1 = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"
        let fen2 = "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"
        state.tree = GameTree(startFen: AppState.startFen)
        let e4 = state.tree.add(Ply(san: "e4", uci: "e2e4", fen: fen1, check: false, mate: false, clock: 300), after: GameTree.root)
        let e5 = state.tree.add(Ply(san: "e5", uci: "e7e5", fen: fen2, check: false, mate: false, clock: 290), after: e4)
        state.positions[fen2] = PositionInfo(fen: fen2, turn: "w", legal: ["g1f3"], check: false, status: "", threat: nil)
        state.positions[fen1] = PositionInfo(fen: fen1, turn: "b", legal: ["e7e5"], check: false, status: "", threat: nil)
        var live = LiveFollow(link: "https://lichess.org/abcdefgh")
        let now = Date()
        live.lastMoveSeen = now.addingTimeInterval(-12)
        state.following = live
        state.current = e5
        let white = state.clockReading(white: true, now: now), black = state.clockReading(white: false, now: now)
        check(state.isTiming && abs(white.seconds - 288) < 0.01 && black.seconds == 290,
              "a live game's side to move ticks between polls: \(white.seconds) \(black.seconds)")
        state.current = e4
        check(!state.isTiming && state.clockReading(white: true, now: now).seconds == 300, "looking back shows the clock as it was")
        state.following = nil
        state.positions[fen1] = nil
        state.positions[fen2] = nil
        state.tree = GameTree(startFen: AppState.startFen)
        state.current = GameTree.root
    }

    /// The players' moves stay the mainline of a game played elsewhere: a
    /// move tried at its last move is a variation, the site's move takes
    /// first place when it comes, and saving keeps that order and the end.
    static func liveGamesKeepTheirMainline() {
        let fens = ["rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
                    "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2",
                    "rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"]
        let e4 = Ply(san: "e4", uci: "e2e4", fen: fens[0], check: false, mate: false, clock: 300)
        let e5 = Ply(san: "e5", uci: "e7e5", fen: fens[1], check: false, mate: false, clock: 298)
        let c5 = Ply(san: "c5", uci: "c7c5", fen: fens[2], check: false, mate: false, clock: -1)
        var tree = GameTree(startFen: AppState.startFen)
        let tip = tree.adoptGame([e4])
        let tried = tree.add(c5, after: tip)
        check(tree.mainline == [tip] && tree.line(through: tried).last == tried, "a move tried at a live game's end is a variation")
        let played = tree.adoptGame([e4, e5])
        check(tree.mainline == [tip, played] && tree[tip].children == [played, tried], "the players' move comes first when it arrives")
        check(tree.adoptGame([e4]) == played && tree.mainline == [tip, played], "an older, shorter answer from the site changes nothing")
        let rows = MoveRow.build(tree)
        check(rows.contains { if case .variation(let s) = $0.kind { return s == tried } else { return false } }, "the tried move is listed as a variation")
        liveMovesBringTheBoardBack(e4, e5)

        let saved = SavedGame(startFen: AppState.startFen, entries: tree.entries, current: tried, tags: [:], result: "*",
                              flipped: false, review: nil, analyses: nil, thinkTimes: nil, liveLink: "https://lichess.org/abcdefgh", gameEnd: tree.gameEnd)
        let (rebuilt, _) = GameTree.rebuild(saved)
        check(rebuilt.mainline == [tip, played] && rebuilt[tip].children == [played, tried] && rebuilt.gameEnd == played,
              "saving keeps the players' move first, the ids and the game's end")

        let later = LoadedGame(tags: [:], startFen: AppState.startFen, plies: [e4, e5, c5], result: "*")
        check(saved.adopting(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [e4, e5], result: "*"), stillLive: true) == nil,
              "a sync with nothing new changes nothing")
        let synced = saved.adopting(later, stillLive: true)
        check(synced?.newMoves == 1 && synced?.game.liveLink != nil, "a background sync counts the new move")
        let ended = saved.adopting(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [e4, e5], result: "1-0"), stillLive: false)
        check(ended?.game.liveLink == nil && ended?.game.result == "1-0", "a game that ended stops being live")
    }

    /// Stepping onto a finished game's last move stamps how it ended: a draw
    /// around that move (not the one before), a resignation or flag from the
    /// losing king in its colour; a mate isn't restamped.
    static func endingsStampTheLastMove() {
        let state = AppState.shared
        let fens = ["rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b KQkq - 1 1",
                    "rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b KQkq - 1 1".replacingOccurrences(of: "rnbqkbnr/pppppppp/8", with: "rnbqkb1r/pppppppp/5n2")]
        let plies = [Ply(san: "Nf3", uci: "g1f3", fen: fens[0], check: false, mate: false, clock: -1),
                     Ply(san: "Nf6", uci: "g8f6", fen: fens[1], check: false, mate: false, clock: -1)]
        for (result, termination, wash) in [("1/2-1/2", "Normal", BrilliantCelebration.Wash.draw), ("1-0", "Normal", .resigned), ("0-1", "Time forfeit", .flagged)] {
            state.present(LoadedGame(tags: ["Termination": termination], startFen: AppState.startFen, plies: plies, result: result))
            let line = state.tree.mainline
            state.go(to: line[0], animated: false)
            state.go(to: line[1])
            // A draw runs from the last move; a loss from the losing king (White's e1, Black's e8), in its colour.
            let origin = wash == .draw ? plies[1].to : result == "1-0" ? Square.index("e8") : Square.index("e1")
            check(state.celebration?.wash == wash && state.celebration?.to == origin && state.celebration?.loserIsWhite == (wash == .draw ? nil : result == "0-1"),
                  "\(result) by \(termination) stamps \(wash) from the right square and side: \(String(describing: state.celebration))")
        }
        // A save from before games marked their end still ends on its last move, and jumping there stamps it.
        var old = SavedGame(startFen: AppState.startFen, entries: state.tree.entries, current: GameTree.root, tags: [:], result: "0-1",
                            flipped: false, review: nil, analyses: nil, thinkTimes: nil)
        old.gameEnd = nil
        let (rebuilt, _) = GameTree.rebuild(old)
        check(rebuilt.gameEnd == rebuilt.mainline.last, "an older finished save ends on its last move")
        state.celebration = nil
        state.go(to: GameTree.root, animated: false)
        state.go(to: state.tree.mainline.last!)
        check(state.celebration?.to == Square.index("e1"), "jumping to the end stamps it too")
        state.celebration = nil
        state.present(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [], result: "*"))
    }

    /// The window shows one page at a time, each with its own board: opening
    /// a game while on Puzzles takes you to Analyse and the puzzle waits on
    /// its page; Appearance goes back to the page you came from; Play opens on
    /// its own empty board.
    static func pagesFollowWhatYouOpen() {
        let state = AppState.shared
        // Opening a saved game from the list, against a temp store, never ~/.chess.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-pages-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        defer {
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
        }
        let saved = SavedGame(startFen: AppState.startFen, entries: [], current: GameTree.root, tags: [:], result: "*",
                              flipped: false, review: nil, analyses: nil, thinkTimes: nil)
        guard let id = try? state.store.save(saved, title: "A game", moves: 0, id: nil),
              let row = ((try? state.store.list()) ?? []).first(where: { $0.id == id }) else { return check(false, "temp store saves") }
        state.turn(to: .puzzles)
        state.puzzle = PuzzleSession(puzzle: Puzzle(id: "p", fen: AppState.startFen, moves: ["e2e4"], rating: 1500, themes: []))
        state.openSaved(row)
        check(state.page == .analyse && state.puzzle == nil && state.savedID == id,
              "opening a saved game on Puzzles shows it on Analyse: \(state.page)")
        state.turn(to: .puzzles)
        check(state.puzzle?.puzzle.id == "p" && state.savedID == nil, "the puzzle waits on its own page")
        state.puzzle = nil
        state.turn(to: .analyse)
        check(state.savedID == id, "and Analyse still has the game")
        state.savedID = nil
        state.savedTitle = nil
        state.turn(to: .play)
        state.open(.settings)
        check(state.page == .settings, "Settings opens")
        state.open(.settings)
        check(state.page == .play, "closing Appearance goes back to Play")
        state.turn(to: .analyse)
        state.open(.play)
        check(state.page == .play && state.boardIsBackdrop, "Play opens on its own empty board, with the bot picker")
        state.showBotPicker = false
        state.turn(to: .analyse)
    }

    /// The menu bar app has its own screen: opening a game or puzzles there
    /// leaves the window's board and page alone, while both list the same games.
    static func menuAppStandsApart() {
        let window = AppState.shared, menu = AppState.menu
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-menu-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        defer {
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
        }
        let saved = SavedGame(startFen: AppState.startFen, entries: [], current: GameTree.root, tags: [:], result: "*",
                              flipped: false, review: nil, analyses: nil, thinkTimes: nil)
        guard let id = try? menu.store.save(saved, title: "Menu game", moves: 0, id: nil) else { return check(false, "temp store saves") }
        menu.refreshSaved()
        check(window.savedGames.contains { $0.id == id }, "a save made from the menu lists in the window too")
        window.turn(to: .play)
        window.savedID = nil
        menu.unseenMoves[id] = 2
        check(window.unseenMoves[id] == 2, "both see the same unseen live moves")
        if let row = menu.savedGames.first(where: { $0.id == id }) { menu.openSaved(row) }
        check(menu.savedID == id && window.savedID == nil && window.page == .play,
              "opening a game in the menu leaves the window's board and page: \(window.page)")
        check(window.unseenMoves[id] == nil, "looking at it in the menu counts as seen")
        menu.turn(to: .puzzles)
        check(window.page == .play, "puzzles in the menu don't turn the window's page")
        let lines = window.live.lineCount, arrows = window.lineArrows
        menu.setLineCount(5)
        menu.setLineArrows(true)
        check(window.live.lineCount == 5 && window.lineArrows, "engine lines set in the menu show in the window too")
        window.setLineCount(lines)
        window.setLineArrows(arrows)
        menu.turn(to: .analyse)
        menu.savedID = nil
        menu.savedTitle = nil
        window.turn(to: .analyse)
        window.refreshSaved()
    }

    /// Exploring a line in a live game: the players' next move takes the
    /// board to it, and the line you were in stays as a variation.
    static func liveMovesBringTheBoardBack(_ e4: Ply, _ e5: Ply) {
        let state = AppState.menu
        state.tree = GameTree(startFen: AppState.startFen)
        let tip = state.tree.adoptGame([e4])
        state.tree.gameEnd = tip
        let explored = state.tree.add(ply("d7d5", "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"), after: tip)
        state.current = explored
        let game: Int64 = -42
        state.savedID = game
        state.merge(LoadedGame(tags: [:], startFen: AppState.startFen, plies: [e4, e5], result: "*"), lastMove: nil)
        let played = state.tree.mainline.last ?? GameTree.root
        check(state.current == played && state.tree[played].ply?.uci == "e7e5",
              "a live move brings the board to it from a line you were exploring")
        check(state.tree.nodes[explored] != nil, "the explored line stays in the tree")
        check(state.unseenMoves[game] == 1, "a move made while the menu bar app is closed counts as unseen: \(state.unseenMoves[game] ?? 0)")
        // The window holds the same game but only the menu polls (found
        // 2026-12-06: the count waited for the window, which never reported).
        AppState.shared.savedID = game
        state.noteGrowth(from: 2, to: 3)
        check(state.unseenMoves[game] == 2, "a move reported by either board counts: \(state.unseenMoves[game] ?? 0)")
        AppState.shared.noteGrowth(from: 2, to: 3)
        check(state.unseenMoves[game] == 2, "the same move reported by both boards counts once: \(state.unseenMoves[game] ?? 0)")
        AppState.shared.savedID = nil
        state.cameOnScreen()
        check(state.unseenMoves[game] == nil, "showing the menu bar app marks it seen")
        state.savedID = nil
        state.tree = GameTree(startFen: AppState.startFen)
    }

    /// A move still in theory keeps its grade; with book moves on it reads
    /// as Book and names its opening.
    static func bookMovesFollowTheSetting() {
        let json = #"{"review":1,"index":0,"class":"best","accuracy":100,"idea":{"text":"x"},"opening":"King's Pawn Game (B00)"}"#
        guard let e4 = try? JSONDecoder().decode(ReviewMove.self, from: Data(json.utf8)) else {
            return check(false, "a review move with an opening decodes")
        }
        check(e4.shown(book: false).class == .best, "with book moves off, theory reads by its grade")
        let book = e4.shown(book: true)
        check(book.class == .book && book.idea.text == "Opening theory: King's Pawn Game (B00).",
              "with book moves on, theory reads as Book with its opening: \(book.idea.text)")
    }

    /// A saved review made under older rating rules is redone when the game
    /// opens, so a sacrifice the old rules called "best" can become brilliant.
    static func oldReviewsAreRedone() {
        let state = AppState.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-rules-\(UUID().uuidString)")
        setenv("CHESS_HOME", folder.path, 1)
        defer {
            unsetenv("CHESS_HOME")
            try? FileManager.default.removeItem(at: folder)
            state.savedID = nil
            state.savedTitle = nil
            state.tree = GameTree(startFen: AppState.startFen)
        }
        let e4 = ply("e2e4", "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
        let verdict = ReviewMove(review: 1, index: 0, class: .best, best: nil, accuracy: 100,
                                 idea: Idea(text: "old", better: nil, betterSan: nil, line: nil), opening: nil)
        func opened(rules: Int?) -> Int {
            let review = SavedGame.Review(nodes: [1], evals: [:], verdicts: [0: verdict], summary: nil, rules: rules)
            let saved = SavedGame(startFen: AppState.startFen, entries: [.init(id: 1, parent: 0, ply: e4)], current: 1,
                                  tags: [:], result: "*", flipped: false, review: review, analyses: nil, thinkTimes: nil)
            guard let id = try? state.store.save(saved, title: "Rules", moves: 1, id: nil),
                  let row = ((try? state.store.list()) ?? []).first(where: { $0.id == id }) else { return -1 }
            state.openSaved(row)
            return state.review.verdicts.count
        }
        check(opened(rules: nil) == 0, "a review under the old rules is redone on opening")
        check(opened(rules: SavedGame.Review.currentRules) == 1, "a review under today's rules is kept")
    }

    static func lookingBackKeepsTheGameLive() {
        let state = AppState.shared
        state.tree = GameTree(startFen: AppState.startFen)
        let e4 = state.tree.add(ply("e2e4", "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"), after: GameTree.root)
        let e5 = state.tree.add(ply("e7e5", "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"), after: e4)
        var match = Match(opponent: .bot(BotLevel(id: "b", name: "Bot", rating: 1000, blurb: "")), youPlayWhite: false,
                          clock: MatchClock(minutes: 1, increment: 0), colourChoice: .black)
        match.tip = e5
        match.whiteLeft = 50
        match.turnStarted = Date().addingTimeInterval(-10)
        state.match = match
        state.current = e4
        let white = state.clockReading(white: true, now: Date())
        check(abs(white.seconds - 40) < 0.5 && state.isTiming, "the bot's clock keeps running while you look back: \(white.seconds)")
        check(state.clockIsLit(white: true) && !state.clockIsLit(white: false) && !state.yourTurn, "the turn is the game's, not the shown move's")
        state.match = nil
        state.tree = GameTree(startFen: AppState.startFen)
    }

    /// The crash on New after playing a move: the player bar read a node the new tree didn't have.
    static func newTreeResetsCurrent() {
        let state = AppState.shared
        state.current = state.tree.add(ply("e2e4", "x"), after: GameTree.root)
        state.tree = GameTree(startFen: AppState.startFen)
        check(state.current == GameTree.root && state.tree.nodes[state.current] != nil, "new tree resets current")
    }

    static func capturesCount() {
        let start = Captures(fen: AppState.startFen)
        check(start.byWhite.isEmpty && start.byBlack.isEmpty && start.whiteLead == 0, "nothing taken at the start")
        // White has taken a black knight and pawn; Black a white pawn.
        let mid = Captures(fen: "r1bqkb1r/pppp1ppp/5n2/8/8/8/PPPP1PPP/RNBQKBNR w KQkq - 0 6")
        check(mid.byWhite == ["bP", "bN"] && mid.byBlack == ["wP"] && mid.whiteLead == 3, "captures \(mid)")
        // A promoted second queen is not a captured pawn.
        let promo = Captures(fen: "Q3k3/8/8/8/8/8/1PPPPPPP/RNBQKBNR w KQ - 0 1")
        check(promo.byBlack.isEmpty, "promotion isn't a capture: \(promo.byBlack)")
    }

    static func soundsFollowTheSite() {
        func move(_ san: String, check: Bool = false, mate: Bool = false) -> Ply {
            Ply(san: san, uci: "e2e4", fen: "", check: check, mate: mate, clock: -1)
        }
        check(Sound.of(move("Qxf7#", check: true, mate: true)) == .checkmate, "mate beats check and capture")
        check(Sound.of(move("Bxf7+", check: true)) == .check, "check beats capture")
        check(Sound.of(move("exd8=Q")) == .promotion, "promotion beats capture")
        check(Sound.of(move("O-O-O")) == .castle && Sound.of(move("Nxe5")) == .capture && Sound.of(move("e4")) == .move, "castle, capture, move")
        let loaded = SoundPlayer().loadedCount
        check(loaded == Sound.allCases.count, "sounds loaded: \(loaded) of \(Sound.allCases.count)")
    }

    /// The slam and glide curves at their key moments, from the site's timings.
    static func flightsFollowTheSite() {
        let slam = HeroMove(pieceID: 0, from: Square.index("g5"), to: Square.index("f7"), style: .slam, start: Date())
        let start = slam.pose(at: 0), hang = slam.pose(at: 0.5), landed = slam.pose(at: slam.landing)
        check(start.travel == 0 && start.lift == 0 && start.scale == 1, "slam starts still")
        check(abs(hang.travel - 0.92) < 1e-6 && hang.lift >= 0.9 && abs(hang.scale - 1.13) < 1e-6, "slam hangs at 92%, lifted, 1.13×")
        check(landed.travel == 1 && landed.lift == 0, "slam lands on its square")
        check(slam.pose(at: 0.76).scale < 0.9, "slam squashes after landing")
        let glide = HeroMove(pieceID: 0, from: Square.index("a1"), to: Square.index("h1"), style: .glide, start: Date())
        let top = glide.pose(at: glide.landing / 2)
        check(top.lift > 0.25 && top.scale > 1.05 && glide.pose(at: glide.landing).travel == 1, "a great move glides in a low arc and lands")
        let great = BrilliantCelebration(from: Square.index("b1"), to: Square.index("c3"), start: .now, wash: .great)
        let afterLanding = BrilliantCelebration.touchdown + 0.2
        check(great.wave(Square.index("d4"), at: afterLanding) > 0.3 && great.wave(Square.index("h8"), at: afterLanding + 0.6) == 0
              && great.dim(Square.index("h8"), at: afterLanding, corridor: great.corridor) == 0,
              "a great move's violet wave stays near it and nothing dims")
        let rook = BrilliantCelebration(from: Square.index("h1"), to: Square.index("h8"), start: .now)
        check(rook.corridor.count == 8, "a rook's whole file stays lit")
        let knight = BrilliantCelebration(from: Square.index("g1"), to: Square.index("f3"), start: .now)
        check(knight.corridor == Set(["g1", "g2", "g3", "f3"].map(Square.index)), "a knight's L stays lit")
        check(rook.wave(Square.index("h7"), at: 1.0) == 0 && rook.wave(Square.index("g7"), at: 0.8) > 0.5,
              "the wave lights only the landing square's colour")
        check(rook.dim(Square.index("a1"), at: 0.3, corridor: rook.corridor) > 0.4
              && rook.dim(Square.index("h4"), at: 0.3, corridor: rook.corridor) == 0, "the board dims outside the path")
        check(abs(BrilliantCelebration.length - 3.32) < 0.01, "the celebration lasts the site's 3.32 s")
    }

    /// Save and reopen in a temp folder: never the real ~/.chess.
    static func savedGamesRoundTrip() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-selfcheck-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let store = try? GameStore(folder: folder) else { return check(false, "store opens") }
        var tree = GameTree(startFen: AppState.startFen)
        let e4 = tree.add(ply("e2e4", "a"), after: GameTree.root)
        let e5 = tree.add(ply("e7e5", "b"), after: e4)
        let c5 = tree.add(ply("c7c5", "c"), after: e4)
        let line = LiveLine(rank: 1, cp: 30, mate: 0, pv: ["e2e4"], san: ["e4"])
        let searched = Analysis(fen: AppState.startFen, depth: 20, nodes: 1, nps: 1, done: true, lines: [line])
        let game = SavedGame(startFen: AppState.startFen, entries: tree.entries, current: c5, tags: ["White": "A"],
                             result: "1-0", flipped: true, review: nil, analyses: [AppState.startFen: searched], thinkTimes: [e4: 2.5])
        guard let id = try? store.save(game, title: "A vs B", moves: 2, id: nil),
              let loaded = (try? store.load(id)) ?? nil else { return check(false, "save and load") }
        let (rebuilt, ids) = GameTree.rebuild(startFen: loaded.startFen, entries: loaded.entries)
        check(rebuilt.mainline.count == 2 && rebuilt[rebuilt.mainline[1]].ply?.uci == "e7e5", "mainline survives")
        check(rebuilt[ids[loaded.current]!].ply?.uci == "c7c5" && loaded.flipped && loaded.tags["White"] == "A", "current, side and tags survive")
        check(ids[e5] == rebuilt.mainline[1], "variation stays second")
        check(loaded.analyses?[AppState.startFen] == searched, "engine searches survive")
        check(loaded.thinkTimes?[e4] == 2.5, "think times survive")
        _ = try? store.save(game, title: "A vs B again", moves: 2, id: id)
        let rows = (try? store.list()) ?? []
        check(rows.count == 1 && rows[0].title == "A vs B again", "saving again updates the same game")
        let second = try? store.save(game, title: "Second", moves: 2, id: nil)
        _ = try? store.save(game, title: "A vs B, saved once more", moves: 2, id: id)
        let order = ((try? store.list()) ?? []).map(\.id)
        check(order == [second, id].compactMap { $0 } && ((try? store.list()) ?? []).last?.createdAt == rows[0].createdAt,
              "saving again keeps a game's place and its created date: \(order)")
        if let second { try? store.delete(second) }
        try? store.delete(id)
        check(((try? store.list()) ?? []).isEmpty, "delete removes it")
        let bot = try? store.save(game, title: "Won vs Club", moves: 2, id: nil, kind: .bot)
        check(((try? store.list()) ?? []).isEmpty && ((try? store.list(.bot)) ?? []).map(\.id) == [bot].compactMap { $0 },
              "bot games keep to their own list")
        check(AppState.historyTitle("You won by checkmate", opponent: "Club") == "Won vs Club"
              && AppState.historyTitle("Club won on time", opponent: "Club") == "Lost vs Club"
              && AppState.historyTitle("Draw by stalemate", opponent: "Club") == "Drew vs Club", "bot game titles")
        var live = game
        live.liveLink = "https://lichess.org/abcdefgh"
        let liveID = try? store.save(live, title: "Live", moves: 2, id: nil)
        let listed = ((try? store.list()) ?? []).first { $0.id == liveID }
        check(listed?.isLive == true && ((try? liveID.flatMap(store.load)) ?? nil)?.liveLink == live.liveLink,
              "a live game is listed as live and keeps its link")
        _ = try? store.save(game, title: "Live", moves: 2, id: liveID)
        check(((try? store.list()) ?? []).first { $0.id == liveID }?.isLive == false, "a game saved after it ends isn't live")
        oldDatabaseGainsKinds()
    }

    /// A games.sqlite from before bot history and created dates opens: its
    /// games stay saved games, dated by their last save.
    static func oldDatabaseGainsKinds() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-selfcheck-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let old = try? Connection(path: folder.appendingPathComponent("games.sqlite").path),
              (try? old.exec("""
                  CREATE TABLE games (id INTEGER PRIMARY KEY, title TEXT NOT NULL, result TEXT NOT NULL,
                      moves INTEGER NOT NULL, saved_at REAL NOT NULL, data TEXT NOT NULL);
                  INSERT INTO games (title, result, moves, saved_at, data) VALUES ('Old one', '1-0', 3, 500, '{}');
                  INSERT INTO games (title, result, moves, saved_at, data) VALUES ('Newer, resaved first', '1-0', 3, 100, '{}');
                  """)) != nil else { return check(false, "old database made") }
        let rows = (try? GameStore(folder: folder).list()) ?? []
        check(rows.map(\.title) == ["Newer, resaved first", "Old one"] && rows.map(\.createdAt.timeIntervalSince1970) == [100, 100],
              "an old database's games stay saved games, in the order they were made: \(rows)")
    }

    /// Your boards save and load; a piece folder needs all twelve pieces; a
    /// sound set replaces only the everyday sounds, never the brilliant ones (temp folder).
    static func appearanceSetsWork() {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("chess-selfcheck-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: home) }
        let store = AppearanceStore(home: home)
        let board = BoardTheme(id: "custom-x", label: "Mine", lightHex: 0xEEEED2, darkHex: 0x769656, moveOnLightHex: 1, moveOnDarkHex: 2)
        try? store.saveBoards([board])
        check(store.boards() == [board] && board.isCustom && !BoardTheme.royal.isCustom, "a board of your own saves and loads")
        check(HexColour.parse("#abc") == 0xAABBCC && HexColour.parse("769656") == 0x769656 && HexColour.parse("#12345") == nil
              && HexColour.format(0x5C44D9) == "#5C44D9", "hex colours read and print")

        let pieces = home.appendingPathComponent("picked/Wood")
        try? fm.createDirectory(at: pieces, withIntermediateDirectories: true)
        for code in PieceSet.codes.dropLast() { fm.createFile(atPath: pieces.appendingPathComponent("\(code).svg").path, contents: Data(PieceArt.svg[code]!.utf8)) }
        check((try? store.importPieces(from: pieces)) == nil, "a piece folder missing bP is refused")
        fm.createFile(atPath: pieces.appendingPathComponent("bP.svg").path, contents: Data(PieceArt.svg["bP"]!.utf8))
        let set = try? store.importPieces(from: pieces)
        check(set?.name == "Wood" && store.pieceSets().map(\.name) == ["Wood"] && set?.source("wK") != nil, "a full piece folder is copied in")
        check((try? store.importPieces(from: pieces))?.name == "Wood 2", "a second copy gets its own name")

        let builtIn = SoundPlayer()
        guard let capture = builtIn.source(of: .capture), let brilliant = builtIn.source(of: .brilliant) else {
            return check(false, "built-in sounds found")
        }
        let sounds = home.appendingPathComponent("picked/Clicky")
        try? fm.createDirectory(at: sounds, withIntermediateDirectories: true)
        check((try? store.importSounds(from: sounds)) == nil, "an empty sound folder is refused")
        for name in ["move", "brilliant"] { try? fm.copyItem(at: capture, to: sounds.appendingPathComponent("\(name).wav")) }
        guard let soundSet = try? store.importSounds(from: sounds) else { return check(false, "a sound folder is copied in") }
        let player = SoundPlayer(set: soundSet)
        check(player.source(of: .move)?.deletingLastPathComponent().lastPathComponent == "Clicky", "your move sound is used")
        check(player.source(of: .capture) == capture, "a sound the set lacks stays built-in")
        check(player.source(of: .brilliant) == brilliant && soundSet.file(for: .brilliant) == nil, "the brilliant sound can't be replaced")
    }

    /// Puzzle rating, solver side, and attempts read back as rating, level and streak (temp folder).
    static func puzzlesKeepScore() {
        check(PuzzleRating.after(1500, attempts: 0, puzzle: 1500, solved: true) == 1532, "an even puzzle solved early is +32")
        check(PuzzleRating.after(1500, attempts: 100, puzzle: 1100, solved: true) - 1500 < 3, "an easy solve barely moves a settled rating")
        check(PuzzleRating.after(1500, attempts: 100, puzzle: 1100, solved: false) < 1485, "missing an easy one costs")
        let p = Puzzle(id: "x", fen: "8/8/8/8/8/8/8/K6k b - - 0 1", moves: ["h1g1", "a1a2"], rating: 1500, themes: [])
        check(p.solverIsWhite, "black moves first, so white solves")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-selfcheck-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let store = try? GameStore(folder: folder) else { return check(false, "store opens for puzzles") }
        let today = Date(), day: TimeInterval = 86_400
        try? store.recordPuzzle("a", solved: true, puzzleRating: 1400, ratingAfter: 1520, at: today.addingTimeInterval(-2 * day))
        try? store.recordPuzzle("b", solved: true, puzzleRating: 1400, ratingAfter: 1540, at: today.addingTimeInterval(-day))
        try? store.recordPuzzle("c", solved: false, puzzleRating: 1600, ratingAfter: 1525, at: today)
        try? store.recordPuzzle("c", solved: true, puzzleRating: 1600, ratingAfter: 1525, at: today)
        guard let progress = try? store.puzzleProgress(today: today) else { return check(false, "puzzle progress reads") }
        check(progress.rating == 1525 && progress.attempts == 4 && progress.solved == 3, "rating and counts: \(progress)")
        check(progress.level.map(\.solved) == [true, true, false, true] && progress.level.first?.id == "a" && Set(progress.seen) == ["a", "b", "c"], "level results and seen puzzles")
        check(progress.streak == 3, "three days in a row: \(progress.streak)")
        check(GameStore.streak(of: ["2026-12-03"], today: today) == 0, "an old solve is no streak")
        try? store.resetPuzzles()
        check((try? store.puzzleProgress(today: today)) == PuzzleProgress(), "starting over clears rating, level and streak")
    }

    /// A stored search answers a request only if it's by the engine asked
    /// for, finished, deep enough and has enough lines.
    static func finishedSearchesAreReused() {
        let line = LiveLine(rank: 1, cp: 0, mate: 0, pv: [], san: [])
        func search(depth: Int, lines: Int, done: Bool = true, engine: String? = nil) -> Analysis {
            Analysis(fen: "f", depth: depth, nodes: 0, nps: 0, done: done, lines: Array(repeating: line, count: lines), engine: engine)
        }
        check(LiveState.reusable(search(depth: 18, lines: 3), engine: "stockfish", depth: 18, lines: 3, legalMoves: 20), "same request reused")
        check(LiveState.reusable(search(depth: 20, lines: 3), engine: "stockfish", depth: 18, lines: 2, legalMoves: nil), "deeper, wider search reused")
        check(!LiveState.reusable(search(depth: 18, lines: 3), engine: "stockfish", depth: 20, lines: 3, legalMoves: 20), "go deeper searches again")
        check(!LiveState.reusable(search(depth: 18, lines: 1), engine: "stockfish", depth: 18, lines: 3, legalMoves: 20), "more lines searches again")
        check(LiveState.reusable(search(depth: 18, lines: 1), engine: "stockfish", depth: 18, lines: 3, legalMoves: 1), "an only move needs one line")
        check(!LiveState.reusable(search(depth: 18, lines: 3, done: false), engine: "stockfish", depth: 18, lines: 3, legalMoves: 20), "unfinished isn't reused")
        check(!LiveState.reusable(search(depth: 24, lines: 3), engine: "sf-18", depth: 18, lines: 3, legalMoves: 20)
              && LiveState.reusable(search(depth: 24, lines: 3, engine: "sf-18"), engine: "sf-18", depth: 18, lines: 3, legalMoves: 20),
              "another engine's search isn't reused; one by the engine asked for is")
        var live = LiveState()
        live.keep(search(depth: 20, lines: 3))
        live.keep(search(depth: 18, lines: 3))
        check(live.finished["f"]?.depth == 20, "the deeper search is kept")
        live.keep(search(depth: 24, lines: 3, done: false))
        check(live.finished["f"]?.done == true, "a finished search beats a deeper unfinished one")
        live.keep(search(depth: 12, lines: 3, engine: "sf-19-lite"))
        check(live.finished["f"]?.engine == "sf-19-lite", "a search by a newly picked engine replaces a deeper one by another")
    }

    static func scoresRead() {
        check(Score(cp: 34, mate: 0).label == "+0.3" && Score(cp: -120, mate: 0).label == "-1.2", "cp labels")
        check(Score(cp: 31997, mate: 3).label == "#3" && Score(cp: -31998, mate: -2).label == "#-2", "mate labels")
        check(abs(Score.even.whiteShare - 0.5) < 1e-9 && Score(cp: 500, mate: 0).whiteShare > 0.8, "white share")
        check(Score(cp: 32000, mate: 0).barShare == 1 && Score(cp: -31995, mate: -5).barShare == 0 && Score(cp: 2000, mate: 0).barShare == 0.98,
              "the eval bar fills completely only once the game is decided")
    }
}
