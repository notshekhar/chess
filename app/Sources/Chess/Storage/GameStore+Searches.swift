import Foundation
import SQLite3

/// Finished engine searches kept across games, so a position any game has
/// reached (the opening moves, above all) is searched once per engine build,
/// not once per game. A game's own searches still travel with its save
/// (SavedGame.analyses); this is the shared copy behind them.
///
/// One row per position, engine and build: the best search so far, by
/// depth and then lines, the same order LiveState.keep uses.
extension GameStore {
    /// Rows kept before the least recently used go. Saved searches measured
    /// 1.2 KB of JSON (1.9 KB at the 95th percentile), so about 25 MB full.
    static let searchLimit = 20_000

    static let createSearches = """
        CREATE TABLE IF NOT EXISTS searches (
            position TEXT NOT NULL,
            engine TEXT NOT NULL,
            build TEXT NOT NULL,
            depth INTEGER NOT NULL,
            lines INTEGER NOT NULL,
            used_at REAL NOT NULL,
            data TEXT NOT NULL,
            PRIMARY KEY (position, engine, build)
        );
        CREATE INDEX IF NOT EXISTS searches_used ON searches (used_at)
        """

    /// The board, side to move, castling and en passant: the FEN without its
    /// move counters, so a position reached by another move order in another
    /// game is the same position.
    static func positionKey(_ fen: String) -> String {
        fen.split(separator: " ").prefix(4).joined(separator: " ")
    }

    /// The best finished search of fen's position by this engine build, as a
    /// search of fen itself. Marks it used, so it outlives ones nobody reaches.
    func bestSearch(of fen: String, engine: String, build: String) throws -> Analysis? {
        let key = Self.positionKey(fen)
        let data = try withDatabase { db in
            let found = try db.query("SELECT data FROM searches WHERE position = ? AND engine = ? AND build = ?",
                                     [key, engine, build]) { columnText($0, 0) }.first
            if found != nil {
                try db.run("UPDATE searches SET used_at = ? WHERE position = ? AND engine = ? AND build = ?",
                           [Date().timeIntervalSince1970, key, engine, build])
            }
            return found
        }
        guard let data else { return nil }
        return try JSONDecoder().decode(Analysis.self, from: Data(data.utf8)).at(fen)
    }

    /// Keeps a finished search unless a deeper one (or as deep with as many
    /// lines) of its position is already there.
    func keepSearch(_ search: Analysis, build: String) throws {
        guard search.done else { return }
        let json = String(decoding: try JSONEncoder().encode(search), as: UTF8.self)
        try withDatabase { db in
            try db.run("""
                INSERT INTO searches (position, engine, build, depth, lines, used_at, data) VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT (position, engine, build) DO UPDATE SET
                    depth = excluded.depth, lines = excluded.lines, used_at = excluded.used_at, data = excluded.data
                WHERE excluded.depth > depth OR (excluded.depth = depth AND excluded.lines > lines)
                """, [Self.positionKey(search.fen), search.engineID, build, search.depth, search.lines.count,
                      Date().timeIntervalSince1970, json])
            try pruneSearches(db)
        }
    }

    private func pruneSearches(_ db: Connection) throws {
        let count = try db.query("SELECT COUNT(*) FROM searches", []) { Int(sqlite3_column_int64($0, 0)) }.first ?? 0
        guard count > Self.searchLimit else { return }
        try db.run("DELETE FROM searches WHERE rowid IN (SELECT rowid FROM searches ORDER BY used_at LIMIT ?)",
                   [count - Self.searchLimit])
    }
}

extension Analysis {
    /// The same search, labelled with another FEN of its position (other move counters).
    func at(_ fen: String) -> Analysis {
        Analysis(fen: fen, depth: depth, nodes: nodes, nps: nps, done: done, lines: lines, engine: engine)
    }
}
