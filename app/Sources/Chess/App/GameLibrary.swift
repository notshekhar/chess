import Observation

/// Your games, shared by the window and the menu bar app: each has its own
/// board, but both list the same saves and bot games, and both see the moves
/// live games have made while nobody looked. A save from either shows in both.
@Observable
@MainActor
final class GameLibrary {
    static let shared = GameLibrary()

    var savedGames: [SavedGameRow] = []
    /// Finished bot games, kept automatically.
    var botGames: [SavedGameRow] = []
    /// Moves that came into saved live games while they weren't on a board, by game.
    var unseenMoves: [Int64: Int] = [:]
}
