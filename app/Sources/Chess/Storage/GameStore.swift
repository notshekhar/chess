import Foundation
import SQLite3

/// Saved games in ~/.chess/games.sqlite (or $CHESS_HOME, which tests point
/// at a temp folder): one row per game, the full state as JSON beside the
/// few columns the library list shows.
///
/// Every call opens its own connection. A connection held for the app's
/// whole life breaks for good ("disk I/O error", "readonly database") once
/// the file or its folder is replaced underneath it; a fresh one each time
/// costs a millisecond and always writes to the file that is there now.
final class GameStore {
    enum Failure: Error, LocalizedError {
        case sqlite(String)
        var errorDescription: String? {
            if case .sqlite(let message) = self { return "Couldn't save: \(message)" }
            return nil
        }
    }

    static var home: URL {
        if let custom = ProcessInfo.processInfo.environment["CHESS_HOME"] { return URL(fileURLWithPath: custom) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".chess")
    }

    private let folder: URL

    /// Opens the store once up front, so a folder that can't be written is reported at launch.
    init(folder: URL = GameStore.home) throws {
        self.folder = folder
        try withDatabase { _ in }
    }

    /// Which list a row belongs to: games you saved, bot games kept on their
    /// own, and games against people on this network.
    enum Kind: String { case saved, bot, local }

    /// Saves a game; with an id it overwrites that save, otherwise adds one.
    /// `created_at` is set once, when the game is first saved; `saved_at`
    /// moves on every save (games save themselves on every change).
    @discardableResult
    func save(_ game: SavedGame, title: String, moves: Int, id: Int64?, kind: Kind = .saved) throws -> Int64 {
        let json = String(decoding: try JSONEncoder().encode(game), as: UTF8.self)
        let now = Date().timeIntervalSince1970
        return try withDatabase { db in
            if let id {
                try db.run("UPDATE games SET title = ?, result = ?, moves = ?, saved_at = ?, data = ?, live_link = ? WHERE id = ?",
                           [title, game.result, moves, now, json, game.liveLink as Any, id])
                if db.changes > 0 { return id }
            }
            try db.run("INSERT INTO games (title, result, moves, created_at, saved_at, data, kind, live_link) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                       [title, game.result, moves, now, now, json, kind.rawValue, game.liveLink as Any])
            return db.lastInsertID
        }
    }

    /// Newest first by when each was first saved, so the list never reorders
    /// as games save themselves.
    func list(_ kind: Kind = .saved) throws -> [SavedGameRow] {
        try withDatabase { db in
            try db.query("SELECT id, title, result, moves, created_at, live_link IS NOT NULL FROM games WHERE kind = ? ORDER BY created_at DESC, id DESC",
                         [kind.rawValue]) { row in
                SavedGameRow(id: sqlite3_column_int64(row, 0), title: columnText(row, 1), result: columnText(row, 2),
                             moves: Int(sqlite3_column_int64(row, 3)), createdAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 4)),
                             isLive: sqlite3_column_int(row, 5) == 1)
            }
        }
    }

    func load(_ id: Int64) throws -> SavedGame? {
        let data = try withDatabase { db in try db.query("SELECT data FROM games WHERE id = ?", [id]) { columnText($0, 0) }.first }
        return try data.map { try JSONDecoder().decode(SavedGame.self, from: Data($0.utf8)) }
    }

    func delete(_ id: Int64) throws {
        try withDatabase { db in try db.run("DELETE FROM games WHERE id = ?", [id]) }
    }

    /// Opens the database (making the folder and tables if they're gone), runs body, closes it.
    func withDatabase<T>(_ body: (Connection) throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let db = try Connection(path: folder.appendingPathComponent("games.sqlite").path)
        try db.exec("""
            CREATE TABLE IF NOT EXISTS games (
                id INTEGER PRIMARY KEY,
                title TEXT NOT NULL,
                result TEXT NOT NULL,
                moves INTEGER NOT NULL,
                saved_at REAL NOT NULL,
                data TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS puzzle_attempts (
                id INTEGER PRIMARY KEY,
                puzzle_id TEXT NOT NULL,
                solved INTEGER NOT NULL,
                puzzle_rating INTEGER NOT NULL,
                rating_after INTEGER NOT NULL,
                at REAL NOT NULL
            );
            \(Self.createSearches)
            """)
        try addMissingColumns(db)
        return try body(db)
    }
}

extension GameStore {
    /// Columns added since the first version, each with what older rows get.
    /// Every row from before bot history was a save. A row from before
    /// created_at was created no later than any row's last save from then on
    /// (ids only grow), so it gets the earliest of those: creation order kept,
    /// even where a resave moved saved_at.
    private static let addedColumns: [(name: String, add: String)] = [
        ("kind", "ALTER TABLE games ADD COLUMN kind TEXT NOT NULL DEFAULT 'saved'"),
        ("created_at", """
            ALTER TABLE games ADD COLUMN created_at REAL NOT NULL DEFAULT 0;
            UPDATE games SET created_at = (SELECT MIN(later.saved_at) FROM games AS later WHERE later.id >= games.id)
            """),
        // Kept beside the JSON so the list can mark live games without decoding every game.
        ("live_link", "ALTER TABLE games ADD COLUMN live_link TEXT"),
        // A save copied from a bot or local game names its source (GameStore+Copies).
        ("copy_of", "ALTER TABLE games ADD COLUMN copy_of INTEGER"),
    ]

    fileprivate func addMissingColumns(_ db: Connection) throws {
        let columns = try db.query("PRAGMA table_info(games)", []) { columnText($0, 1) }
        for column in Self.addedColumns where !columns.contains(column.name) {
            try db.exec(column.add)
        }
    }
}

/// One open SQLite connection, closed when it goes away.
final class Connection {
    private var db: OpaquePointer?

    init(path: String) throws {
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            let error = failure()
            sqlite3_close(db)
            db = nil
            throw error
        }
        sqlite3_extended_result_codes(db, 1)
        // The menu bar board and the window can save at the same moment.
        sqlite3_busy_timeout(db, 2000)
    }

    deinit { sqlite3_close(db) }

    var changes: Int32 { sqlite3_changes(db) }
    var lastInsertID: Int64 { sqlite3_last_insert_rowid(db) }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }

    func run(_ sql: String, _ values: [Any]) throws {
        _ = try query(sql, values) { _ in () }
    }

    func query<Row>(_ sql: String, _ values: [Any], _ read: (OpaquePointer) -> Row) throws -> [Row] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (i, value) in values.enumerated() { bind(statement, Int32(i + 1), value) }
        var rows: [Row] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(read(statement))
            case SQLITE_DONE: return rows
            default: throw failure()
            }
        }
    }

    /// The message with its extended code, so a report says which I/O step failed.
    private func failure() -> GameStore.Failure {
        let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open the database"
        let code = db.map { sqlite3_extended_errcode($0) } ?? SQLITE_CANTOPEN
        return .sqlite("\(message) (SQLite \(code))")
    }

    /// SQLite must copy bound text: the Swift string's buffer doesn't outlive the call.
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func bind(_ statement: OpaquePointer, _ index: Int32, _ value: Any) {
        switch value {
        case let s as String: sqlite3_bind_text(statement, index, s, -1, Self.transient)
        case let i as Int: sqlite3_bind_int64(statement, index, Int64(i))
        case let i as Int64: sqlite3_bind_int64(statement, index, i)
        case let d as Double: sqlite3_bind_double(statement, index, d)
        default: sqlite3_bind_null(statement, index)
        }
    }
}

func columnText(_ row: OpaquePointer, _ column: Int32) -> String {
    sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
}
