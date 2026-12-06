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
    /// Games against people on this network, kept from the first move.
    var localGames: [SavedGameRow] = []
    /// Moves live games have made since you last looked, by game.
    var unseenMoves: [Int64: Int] = [:]
    /// How far into each live game you've looked, in plies. Unseen moves are
    /// the game's length past this, so every board and the background sync
    /// can report the same move without it counting twice or being missed.
    private var seenUpTo: [Int64: Int] = [:]

    /// Game id has been looked at with `plies` moves in it.
    func saw(_ id: Int64, upTo plies: Int) {
        seenUpTo[id] = plies
        if unseenMoves[id] != nil { unseenMoves[id] = nil }
    }

    /// Game id grew from `before` plies to `after`; seen at once if a board
    /// showing it is in view, else the moves past the last look are unseen.
    func grew(_ id: Int64, from before: Int, to after: Int, inView: Bool) {
        if inView { return saw(id, upTo: after) }
        let seen = seenUpTo[id] ?? before
        seenUpTo[id] = seen
        let unseen = after - seen
        unseenMoves[id] = unseen > 0 ? unseen : nil
    }
}
