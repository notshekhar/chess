import Foundation

/// The shared search store: a position searched in one game answers it in
/// any other, until more depth or lines are asked for or the engine changes.
extension SelfCheck {
    static func searchesAreSharedAcrossGames() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chess-selfcheck-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let store = try? GameStore(folder: folder) else { return check(false, "store opens for searches") }
        let line = LiveLine(rank: 1, cp: 30, mate: 0, pv: ["e2e4"], san: ["e4"])
        let fen = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        func search(depth: Int, lines: Int, done: Bool = true, fen: String = fen) -> Analysis {
            Analysis(fen: fen, depth: depth, nodes: 0, nps: 0, done: done, lines: Array(repeating: line, count: lines), engine: "stockfish")
        }
        func best(_ fen: String = fen, build: String = "SF 17") -> Analysis? {
            try? store.bestSearch(of: fen, engine: "stockfish", build: build)
        }

        try? store.keepSearch(search(depth: 18, lines: 3, done: false), build: "SF 17")
        check(best() == nil, "an unfinished search isn't shared")
        try? store.keepSearch(search(depth: 18, lines: 3), build: "SF 17")
        try? store.keepSearch(search(depth: 16, lines: 5), build: "SF 17")
        check(best()?.depth == 18 && best()?.lines.count == 3, "a shallower search doesn't replace a deeper one")
        try? store.keepSearch(search(depth: 18, lines: 5), build: "SF 17")
        check(best()?.lines.count == 5, "as deep with more lines replaces it")
        try? store.keepSearch(search(depth: 20, lines: 1), build: "SF 17")
        check(best()?.depth == 20, "a deeper search replaces it")

        let transposed = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 6 4"
        check(best(transposed)?.fen == transposed, "the same position with other move counters is found, under its own FEN")
        check(best(build: "SF 18") == nil, "another build of the engine searches again")
        check(best("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1") == nil, "another position isn't found")
    }
}
