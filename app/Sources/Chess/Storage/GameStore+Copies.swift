import Foundation
import SQLite3

/// A bot or local game is reviewed as a save of its own: copied once into
/// your saved games, and found again by its source, so Review always lands
/// on the same copy.
extension GameStore {
    /// The save copied from `source`, if one was made and is still there.
    func copy(of source: Int64) throws -> Int64? {
        try withDatabase { db in
            try db.query("SELECT id FROM games WHERE kind = ? AND copy_of = ? ORDER BY id DESC LIMIT 1",
                         [Kind.saved.rawValue, source]) { sqlite3_column_int64($0, 0) }.first
        }
    }

    /// Saves `game` as a new save copied from `source`.
    func saveCopy(_ game: SavedGame, title: String, moves: Int, of source: Int64) throws -> Int64 {
        let id = try save(game, title: title, moves: moves, id: nil, kind: .saved)
        try withDatabase { db in try db.run("UPDATE games SET copy_of = ? WHERE id = ?", [source, id]) }
        return id
    }
}
