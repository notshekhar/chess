import SwiftUI

/// The live engine on the board's position, like the site's Stockfish card:
/// it stops at a depth (EngineDepths, set in Settings), and "Go deeper" raises it.
struct LiveState {
    var enabled = true
    var lineCount = 3
    /// "Go deeper" was pressed for this position: search to EngineDepths.deeper.
    var wentDeeper = false
    /// The newest snapshot, kept with its FEN so a new position doesn't flash
    /// an empty card or snap the eval bar to 0.00 before its first result.
    var analysis: Analysis?
    /// The best search of every position so far, saved with the game: going
    /// back to a position shows its lines at once, and a finished one is used
    /// as it is instead of running Stockfish again.
    var finished: [String: Analysis] = [:]

    /// Whether a finished search answers what's being asked: by the engine
    /// asked for, deep enough, and with enough lines (or every legal move,
    /// when there are fewer).
    static func reusable(_ done: Analysis?, engine: String, depth: Int, lines: Int, legalMoves: Int?) -> Bool {
        guard let done, done.done, done.engineID == engine, done.depth >= depth else { return false }
        return done.lines.count >= min(lines, legalMoves ?? lines)
    }

    /// Whether the lines on screen stay up over a new update: a new search
    /// (Go deeper, or coming back to a position) restarts at depth 1, since
    /// Stockfish can't extend a search, so the deeper lines stay until it
    /// passes them. Another engine's lines give way at once.
    static func holds(_ shown: Analysis?, against update: Analysis) -> Bool {
        guard let shown, shown.fen == update.fen, shown.engineID == update.engineID else { return false }
        return shown.depth > update.depth && shown.lines.count >= update.lines.count
    }

    /// Keeps the better of two searches of one position: finished beats
    /// unfinished, then deeper, then more lines. A search by another engine
    /// replaces it: the newest pick is the one asked about.
    mutating func keep(_ a: Analysis) {
        if let old = finished[a.fen], old.engineID == a.engineID {
            let rank = { (x: Analysis) in (x.done ? 1 : 0, x.depth, x.lines.count) }
            if rank(old) > rank(a) { return }
        }
        finished[a.fen] = a
    }
}

extension AppState {
    /// Live lines for the position on the board, or none while they're for an older one.
    var liveLines: [LiveLine] {
        guard live.enabled, let a = live.analysis, a.fen == fen else { return [] }
        return a.lines
    }

    /// What the engine card shows: the board's lines, or the previous
    /// position's (marked stale) until the first result arrives, so the card
    /// keeps its height while stepping through a game.
    var shownLines: (lines: [LiveLine], stale: Bool) {
        guard live.enabled, let a = live.analysis else { return ([], false) }
        return (a.lines, a.fen != fen)
    }

    var liveDepth: Int? {
        guard live.enabled, let a = live.analysis, a.fen == fen else { return nil }
        return a.depth
    }

    /// Whether Stockfish searches the board: with the engine on, or quietly
    /// for the eval bar alone. Never during an unsolved puzzle: the bar would
    /// give the answer away.
    var engineRunning: Bool {
        if let puzzle, !puzzle.isOver { return false }
        // Play and Local boards are games: they're reviewed on Analyse.
        if isGamePage || workingOffscreen { return false }
        return live.enabled || evalBarOnly
    }

    /// The bar-only search's score for the board, when the engine itself is off.
    private var quietScore: Score? {
        guard !live.enabled, engineRunning, let a = live.analysis, a.fen == fen else { return nil }
        return a.lines.first?.score
    }

    /// What the eval bar shows: the live engine, else the review, else the last known score.
    var barScore: Score {
        if position?.status == "checkmate" { return Score(cp: position!.whiteToMove ? -32000 : 32000, mate: 0) }
        if let top = liveLines.first { return top.score }
        if let quietScore { return quietScore }
        if let reviewed = reviewEval(at: current) { return reviewed }
        if position?.isOver == true { return .even }
        return live.analysis?.lines.first?.score ?? .even
    }

    /// The first move of each engine line here, best first, for the board's
    /// arrows: only the best unless every line's arrow is switched on.
    var engineArrows: [EngineArrow] {
        if isGamePage { return [] }
        let lines = lineArrows ? liveLines : Array(liveLines.prefix(1))
        return lines.compactMap { line in
            guard let uci = line.pv.first else { return nil }
            return EngineArrow(rank: line.rank, from: Square.index(String(uci.prefix(2))),
                               to: Square.index(String(uci.dropFirst(2).prefix(2))))
        }
    }

    /// Both boards draw the same arrows.
    func setLineArrows(_ on: Bool) {
        for board in AppState.boards { board.lineArrows = on }
    }

    func restartAnalysis() {
        guard engineRunning, engineName != nil else { return }
        live.wentDeeper = false
        analyse()
    }

    /// Where the search stops: Go deeper's depth once pressed, else the
    /// engine's, or the eval bar's when only the bar is searching.
    var searchDepth: Int {
        if live.wentDeeper { return depths.deeper }
        return live.enabled ? depths.engine : depths.evalBar
    }

    /// How far the search has got, as the engine cards say it: "Depth 18",
    /// "Thinking…", "Off · bar only", or how the game ended.
    var searchStatus: String {
        if let over = position?.status, !over.isEmpty { return over.capitalized }
        guard let depth = liveDepth else {
            if live.enabled { return "Thinking…" }
            return engineRunning ? "Off · bar only" : "Off"
        }
        return "Depth \(depth)"
    }

    var canGoDeeper: Bool { live.enabled && !live.wentDeeper && (liveDepth ?? 0) < depths.deeper }

    func goDeeper() {
        guard canGoDeeper else { return }
        live.wentDeeper = true
        analyse()
    }

    /// Settings changed a depth: saved, and every board searches to it.
    func setDepths(_ next: EngineDepths) {
        let next = next.adjusted()
        next.save()
        for board in AppState.boards { board.useDepths(next) }
    }

    func useDepths(_ next: EngineDepths) {
        guard depths != next else { return }
        depths = next
        analyse()
    }

    func setEngine(_ on: Bool) {
        live.enabled = on
        refreshSearch()
    }

    /// The eval bar keeps moving with the engine off (a bot game, say).
    func setEvalBarOnly(_ on: Bool) {
        evalBarOnly = on
        refreshSearch()
    }

    /// Starts or stops the search to match the switches.
    private func refreshSearch() {
        if engineRunning { restartAnalysis() } else { client.fire("stop") }
    }

    /// The window and the menu bar app show the same number of lines.
    static let lineCountKey = "engineLines"

    func setLineCount(_ n: Int) {
        UserDefaults.standard.set(n, forKey: Self.lineCountKey)
        for board in AppState.boards { board.showLines(n) }
    }

    func showLines(_ n: Int) {
        guard live.lineCount != n else { return }
        live.lineCount = n
        analyse()
    }

    /// The saved line count, or 3.
    static var savedLineCount: Int {
        let n = UserDefaults.standard.integer(forKey: lineCountKey)
        return (1...5).contains(n) ? n : 3
    }

    /// Searches the board's position, unless a finished search already answers it.
    func analyse() {
        guard engineRunning else { return }
        // The bar needs only the best line.
        let lines = live.enabled ? live.lineCount : 1
        let answers = { (a: Analysis?) in
            LiveState.reusable(a, engine: self.searchEngine, depth: self.searchDepth, lines: lines, legalMoves: self.position?.legal.count)
        }
        var done = live.finished[fen]
        if !answers(done), let shared = sharedSearch(), answers(shared) {
            live.keep(shared)
            done = shared
        }
        if answers(done) {
            client.fire("stop")
            live.analysis = done
            return
        }
        // Show what's known while the engine carries on.
        if let done { live.analysis = done }
        client.fire("analyse", ["fen": fen, "multipv": lines, "depth": searchDepth, "engine": searchEngine])
    }

    func received(_ analysis: Analysis) {
        live.keep(analysis)
        if analysis.done {
            scheduleAutosave()
            share(analysis)
        }
        guard analysis.fen == fen, !LiveState.holds(live.analysis, against: analysis) else { return }
        live.analysis = analysis
    }

    /// Another game's search of this position by the engine asked for, if the
    /// shared store has one (GameStore+Searches).
    private func sharedSearch() -> Analysis? {
        guard let build = engineBuild(searchEngine) else { return nil }
        return try? store.bestSearch(of: fen, engine: searchEngine, build: build)
    }

    /// Puts a finished search where every game can reuse it.
    private func share(_ analysis: Analysis) {
        guard let build = engineBuild(analysis.engineID) else { return }
        try? store.keepSearch(analysis, build: build)
    }
}

/// One engine line's first move on the board; rank 1 is the best.
struct EngineArrow: Hashable {
    let rank: Int
    let from: Int
    let to: Int
}
