import Foundation

/// A tactics puzzle from chess-engine's shipped set. It starts one move
/// early, as on Lichess: `moves[0]` is the opponent's move, and the solver
/// plays every other move after it.
struct Puzzle: Codable, Equatable, Identifiable {
    let id: String
    let fen: String
    let moves: [String]
    let rating: Int
    let themes: [String]

    /// The solver moves second, so plays the side not to move in the FEN.
    var solverIsWhite: Bool { fen.split(separator: " ").dropFirst().first == "b" }
}

/// A theme the puzzle list can be narrowed to; the id is Lichess's tag.
struct PuzzleTheme: Identifiable, Hashable {
    let id: String
    let name: String

    static let all: [PuzzleTheme] = [
        .init(id: "", name: "Mixed"), .init(id: "mateIn1", name: "Mate in 1"), .init(id: "mateIn2", name: "Mate in 2"),
        .init(id: "mateIn3", name: "Mate in 3"), .init(id: "fork", name: "Fork"), .init(id: "pin", name: "Pin"),
        .init(id: "skewer", name: "Skewer"), .init(id: "discoveredAttack", name: "Discovered"),
        .init(id: "sacrifice", name: "Sacrifice"), .init(id: "deflection", name: "Deflection"),
        .init(id: "backRankMate", name: "Back rank"), .init(id: "hangingPiece", name: "Hanging piece"),
        .init(id: "endgame", name: "Endgame"),
    ]

    static func named(_ id: String) -> PuzzleTheme { all.first { $0.id == id } ?? all[0] }
}

/// The player's puzzle rating: Elo against each puzzle's own rating, moving
/// fast while there are few results to go on and settling after.
enum PuzzleRating {
    static let start = 1500

    static func after(_ rating: Int, attempts: Int, puzzle: Int, solved: Bool) -> Int {
        let expected = 1 / (1 + pow(10, Double(puzzle - rating) / 400))
        let k: Double = attempts < 10 ? 64 : attempts < 40 ? 32 : 20
        return rating + Int((k * ((solved ? 1 : 0) - expected)).rounded())
    }
}

/// The puzzle on the board and how solving it is going.
struct PuzzleSession: Equatable {
    let puzzle: Puzzle
    /// The index in `puzzle.moves` of the move expected next.
    var step = 0
    /// The last move of the solution so far; moves are only taken from here.
    var tip = GameTree.root
    var phase = Phase.waiting
    /// A wrong move, a hint or the solution: it can't count as solved now.
    var missed = false
    var hints = 0
    /// Whether this puzzle's result is in the database yet.
    var recorded = false
    /// Opened again from the path: practice, so its first result stands.
    var isRetry = false
    var ratingChange: Int?
    /// The solved card was closed, to look at the board.
    var cardDismissed = false

    enum Phase: Equatable {
        case waiting   // the opponent's move is on its way
        case solving   // your move
        case correct   // right, the reply is on its way
        case wrong     // that wasn't it; the board takes it back
        case solved
        case failed    // the solution was shown
    }

    init(puzzle: Puzzle) { self.puzzle = puzzle }

    var isOver: Bool { phase == .solved || phase == .failed }
    var expected: String? { step < puzzle.moves.count ? puzzle.moves[step] : nil }
}

/// One tile on the path: which puzzle it was and how the first try went.
struct PuzzleResult: Equatable {
    let id: String
    let solved: Bool
}

/// One puzzle tried: how it went and what it did to your rating.
struct PuzzleAttempt: Identifiable, Equatable {
    let id: Int64
    let puzzleID: String
    let solved: Bool
    let puzzleRating: Int
    let ratingChange: Int
    let at: Date
}

/// What the puzzle panel shows: rating, streak, and the current level's tiles.
struct PuzzleProgress: Equatable {
    var rating = PuzzleRating.start
    var attempts = 0
    var solved = 0
    /// Days in a row, up to today or yesterday, with a puzzle solved.
    var streak = 0
    var seen: [String] = []
    /// Results on the current level, oldest first.
    var level: [PuzzleResult] = []
    /// Every puzzle tried, newest first, for the Puzzles panel.
    var history: [PuzzleAttempt] = []

    /// Every this many puzzles is a level, a screen of the path.
    static let levelSize = 20
    var levelNumber: Int { attempts / Self.levelSize + 1 }
}
