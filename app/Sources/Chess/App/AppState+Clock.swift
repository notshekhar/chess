import Foundation

/// The clocks beside the board and the time each move took, like chess.com's:
/// a loaded game reads them from its `[%clk]` comments and TimeControl tag;
/// moves played on this board are timed as you make them.
extension AppState {
    /// A move played here keeps the time it took, unless the game already
    /// has a clock for it or it was timed before (replaying a move isn't thinking).
    func recordThinkTime(_ seconds: Double, for id: Int) {
        guard (tree[id].ply?.clock ?? -1) < 0, thinkTimes[id] == nil else { return }
        thinkTimes[id] = seconds
    }

    /// Seconds a move took: timed here, or the drop in that side's clock
    /// since its previous move, plus the increment it earned.
    func timeSpent(_ id: Int) -> Double? {
        if let seconds = thinkTimes[id] { return seconds }
        guard let clock = tree.nodes[id]?.ply?.clock, clock >= 0 else { return nil }
        guard let before = clockBefore(id) else { return nil }
        return Double(max(0, before - clock + timeControl.increment))
    }

    /// The game clock after the latest move by that side on the way to the current node.
    func clock(white: Bool) -> Int? {
        for id in tree.path(to: current).reversed() where tree.isWhiteMove(id) == white {
            if let c = tree[id].ply?.clock, c >= 0 { return c }
        }
        return nil
    }

    /// What a side's clock should read at the shown move.
    func clockReading(white: Bool, now: Date) -> ClockReading {
        // A running bot game shows its live clocks even while you look back
        // (the move list shows where you are); a finished one, at its last
        // move, shows how it ended (a flag shows 0:00).
        if let match, match.clock.isTimed, match.isRunning || current == match.tip {
            var left = match.timeLeft(white: white)
            if match.isRunning, tree.whiteToMove(match.tip) == white { left -= match.thinking(now: now) }
            return ClockReading(seconds: max(0, left), countsDown: true)
        }
        if let seconds = clock(white: white) {
            return ClockReading(seconds: max(0, Double(seconds) - liveThinking(white: white, now: now)), countsDown: true)
        }
        // Before a side's first move its clock shows the starting time.
        if let base = timeControl.base, hasGameClocks {
            return ClockReading(seconds: max(0, Double(base) - liveThinking(white: white, now: now)), countsDown: true)
        }
        let path = tree.path(to: current)
        var used = path.filter { tree.isWhiteMove($0) == white }.compactMap { thinkTimes[$0] }.reduce(0, +)
        if isTiming, position?.whiteToMove == white { used += now.timeIntervalSince(turnStarted) }
        return ClockReading(seconds: used, countsDown: false)
    }

    /// The side to move's clock runs at the tip of a line you're playing:
    /// a fresh board, or right after a move made here. A running bot game's
    /// clock always runs.
    var isTiming: Bool {
        if boardIsBackdrop { return false }
        if let match, match.isRunning { return !match.isPaused }
        if isAtLiveTip { return hasGameClocks }
        guard node.children.isEmpty, clock(white: true) == nil, clock(white: false) == nil else { return false }
        return current == GameTree.root || thinkTimes[current] != nil
    }

    /// Whether a side's clock is lit as the one running: in a running bot
    /// game the side to move in the game, else the side to move on the board.
    func clockIsLit(white: Bool) -> Bool {
        if let match, match.isRunning { return tree.whiteToMove(match.tip) == white }
        return position?.whiteToMove == white && position?.isOver != true
    }

    /// On the latest move of a game being followed live, where its clock runs.
    var isAtLiveTip: Bool {
        following != nil && current == (tree.mainline.last ?? GameTree.root)
    }

    /// How long the side to move in a followed live game has been thinking,
    /// so its clock runs between polls instead of jumping on each move.
    private func liveThinking(white: Bool, now: Date) -> Double {
        guard isAtLiveTip, let following, position?.whiteToMove == white, position?.isOver != true else { return 0 }
        return max(0, now.timeIntervalSince(following.lastMoveSeen))
    }

    private var hasGameClocks: Bool {
        tree.mainline.contains { (tree[$0].ply?.clock ?? -1) >= 0 }
    }

    /// The longest move in the game, which the move list's time bars are scaled to.
    var longestMove: Double {
        tree.mainline.compactMap(timeSpent).max() ?? 0
    }

    var timeControl: TimeControl { TimeControl(tag: tags["TimeControl"]) }

    /// The same side's clock before this move: its previous move's, or the
    /// starting time for its first.
    private func clockBefore(_ id: Int) -> Int? {
        guard let parent = tree[id].parent, let previous = tree[parent].parent else {
            return timeControl.base
        }
        if previous == GameTree.root { return timeControl.base }
        let clock = tree[previous].ply?.clock ?? -1
        return clock >= 0 ? clock : nil
    }
}

/// A clock face: time left (a game's clock) or time used (moves timed here).
struct ClockReading {
    let seconds: Double
    let countsDown: Bool
}

/// A PGN TimeControl tag: "600", "180+2", or FIDE's classical periods
/// "40/7200+0:1800+30" (read as the first period, 7200+0). Daily games
/// ("1/259200" alone) have no base.
struct TimeControl {
    let base: Int?
    let increment: Int

    init(tag: String?) {
        let tag = tag ?? ""
        let firstPeriod = tag.split(separator: ":").first.map(String.init) ?? ""
        let isPeriods = tag.contains(":") && firstPeriod.contains("/")
        let period = isPeriods ? String(firstPeriod.split(separator: "/").last ?? "") : tag
        let parts = period.split(separator: "+")
        base = parts.first.flatMap { Int($0) }
        increment = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    }
}

/// "12.4s" under a minute, "1:05" from there, as chess.com's move list shows them.
func formatMoveTime(_ seconds: Double) -> String {
    if seconds < 60 {
        let tenths = (seconds * 10).rounded() / 10
        return tenths == tenths.rounded() ? "\(Int(tenths))s" : String(format: "%.1fs", tenths)
    }
    let whole = Int(seconds.rounded())
    return String(format: "%d:%02d", whole / 60, whole % 60)
}
