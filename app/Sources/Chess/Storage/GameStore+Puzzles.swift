import Foundation
import SQLite3

/// Puzzle results, one row per attempt, beside the saved games. The rating,
/// streak and path are all read back from these rows.
extension GameStore {
    func recordPuzzle(_ id: String, solved: Bool, puzzleRating: Int, ratingAfter: Int, at date: Date = Date()) throws {
        try withDatabase { db in
            try db.run("INSERT INTO puzzle_attempts (puzzle_id, solved, puzzle_rating, rating_after, at) VALUES (?, ?, ?, ?, ?)",
                       [id, solved ? 1 : 0, puzzleRating, ratingAfter, date.timeIntervalSince1970])
        }
    }

    /// Forgets every puzzle result: rating, streak and path start over.
    func resetPuzzles() throws {
        try withDatabase { db in try db.exec("DELETE FROM puzzle_attempts") }
    }

    func puzzleProgress(today: Date = Date()) throws -> PuzzleProgress {
        try withDatabase { db in
            var progress = PuzzleProgress()
            let rows = try db.query("SELECT id, puzzle_id, solved, puzzle_rating, rating_after, at FROM puzzle_attempts ORDER BY id", []) { row in
                (id: sqlite3_column_int64(row, 0), result: PuzzleResult(id: columnText(row, 1), solved: sqlite3_column_int(row, 2) == 1),
                 puzzleRating: Int(sqlite3_column_int(row, 3)), after: Int(sqlite3_column_int(row, 4)),
                 at: Date(timeIntervalSince1970: sqlite3_column_double(row, 5)))
            }
            let results = rows.map(\.result)
            progress.attempts = results.count
            progress.solved = results.filter(\.solved).count
            progress.rating = rows.last?.after ?? PuzzleRating.start
            progress.level = Array(results.suffix(results.count % PuzzleProgress.levelSize))
            // Each attempt's change is from the rating the one before it left.
            let before = [PuzzleRating.start] + rows.map(\.after).dropLast()
            progress.history = zip(rows, before).map { row, rating in
                PuzzleAttempt(id: row.id, puzzleID: row.result.id, solved: row.result.solved, puzzleRating: row.puzzleRating,
                              ratingChange: row.after - rating, at: row.at)
            }.reversed()
            progress.seen = try db.query("SELECT DISTINCT puzzle_id FROM puzzle_attempts", []) { columnText($0, 0) }
            let days = try db.query("SELECT DISTINCT date(at, 'unixepoch', 'localtime') FROM puzzle_attempts WHERE solved = 1", []) { columnText($0, 0) }
            progress.streak = Self.streak(of: Set(days), today: today)
            return progress
        }
    }

    /// Days in a row with a solve, counting back from today, or from
    /// yesterday when today has none yet (the streak isn't lost till midnight).
    static func streak(of days: Set<String>, today: Date) -> Int {
        let calendar = Calendar.current
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        var day = days.contains(format.string(from: today)) ? today : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var count = 0
        while days.contains(format.string(from: day)) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }
}
