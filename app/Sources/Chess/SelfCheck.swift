import Foundation

/// `Chess --selfcheck`: the app's own logic (FEN placement, piece identity
/// across moves, the game tree, the move list's rows), checked without a window.
@MainActor
enum SelfCheck {
    private static var failures = 0

    static func run() -> Int32 {
        placementReadsFEN()
        premoveReach()
        timeControlsRead()
        trackerSlidesAndCaptures()
        trackerCastles()
        treeBranches()
        moveRowsSplitAtVariations()
        scoresRead()
        newTreeResetsCurrent()
        capturesCount()
        soundsFollowTheSite()
        flightsFollowTheSite()
        savedGamesRoundTrip()
        finishedSearchesAreReused()
        print(failures == 0 ? "selfcheck: ok" : "selfcheck: \(failures) failed")
        return failures == 0 ? 0 : 1
    }

    private static func check(_ ok: Bool, _ what: String) {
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

    static func premoveReach() {
        let board = placement(of: AppState.startFen)
        let knight = Set(Premove.reach(from: Square.index("g1"), on: board))
        check(knight == Set(["f3", "h3"].map(Square.index)), "a knight premoves to its jumps, not onto its own pieces")
        let pawn = Set(Premove.reach(from: Square.index("e2"), on: board))
        check(pawn == Set(["e3", "e4", "d3", "f3"].map(Square.index)), "a pawn premoves forward and to both captures")
        let rook = Premove.reach(from: Square.index("a8"), on: [Square.index("a8"): "bR", Square.index("a1"): "wR"])
        check(rook.contains(Square.index("a1")) && rook.count == 14, "a premove slides through pieces that may move")
        check(Premove(from: Square.index("e7"), to: Square.index("e8")).uci(promoting: true) == "e7e8q", "a premove promotes to a queen")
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

    /// The slam and spin curves at their key moments, from the site's timings.
    static func flightsFollowTheSite() {
        let slam = HeroMove(pieceID: 0, from: Square.index("g5"), to: Square.index("f7"), style: .slam, start: Date())
        let start = slam.pose(at: 0), hang = slam.pose(at: 0.5), landed = slam.pose(at: slam.landing)
        check(start.travel == 0 && start.lift == 0 && start.scale == 1, "slam starts still")
        check(abs(hang.travel - 0.92) < 1e-6 && hang.lift >= 0.9 && abs(hang.scale - 1.13) < 1e-6, "slam hangs at 92%, lifted, 1.13×")
        check(landed.travel == 1 && landed.lift == 0, "slam lands on its square")
        check(slam.pose(at: 0.76).scale < 0.9, "slam squashes after landing")
        let spin = HeroMove(pieceID: 0, from: Square.index("a1"), to: Square.index("h1"), style: .spin, start: Date())
        check(abs(abs(spin.pose(at: spin.landing - 0.0001).rotation) - 2 * .pi) < 0.01, "spin turns once")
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
        try? store.delete(id)
        check(((try? store.list()) ?? []).isEmpty, "delete removes it")
    }

    /// A stored search answers a request only if it's finished, deep enough and has enough lines.
    static func finishedSearchesAreReused() {
        let line = LiveLine(rank: 1, cp: 0, mate: 0, pv: [], san: [])
        func search(depth: Int, lines: Int, done: Bool = true) -> Analysis {
            Analysis(fen: "f", depth: depth, nodes: 0, nps: 0, done: done, lines: Array(repeating: line, count: lines))
        }
        check(LiveState.reusable(search(depth: 18, lines: 3), depth: 18, lines: 3, legalMoves: 20), "same request reused")
        check(LiveState.reusable(search(depth: 20, lines: 3), depth: 18, lines: 2, legalMoves: nil), "deeper, wider search reused")
        check(!LiveState.reusable(search(depth: 18, lines: 3), depth: 20, lines: 3, legalMoves: 20), "go deeper searches again")
        check(!LiveState.reusable(search(depth: 18, lines: 1), depth: 18, lines: 3, legalMoves: 20), "more lines searches again")
        check(LiveState.reusable(search(depth: 18, lines: 1), depth: 18, lines: 3, legalMoves: 1), "an only move needs one line")
        check(!LiveState.reusable(search(depth: 18, lines: 3, done: false), depth: 18, lines: 3, legalMoves: 20), "unfinished isn't reused")
        var live = LiveState()
        live.keep(search(depth: 20, lines: 3))
        live.keep(search(depth: 18, lines: 3))
        check(live.finished["f"]?.depth == 20, "the deeper search is kept")
        live.keep(search(depth: 24, lines: 3, done: false))
        check(live.finished["f"]?.done == true, "a finished search beats a deeper unfinished one")
    }

    static func scoresRead() {
        check(Score(cp: 34, mate: 0).label == "+0.3" && Score(cp: -120, mate: 0).label == "-1.2", "cp labels")
        check(Score(cp: 31997, mate: 3).label == "#3" && Score(cp: -31998, mate: -2).label == "#-2", "mate labels")
        check(abs(Score.even.whiteShare - 0.5) < 1e-9 && Score(cp: 500, mate: 0).whiteShare > 0.8, "white share")
    }
}
