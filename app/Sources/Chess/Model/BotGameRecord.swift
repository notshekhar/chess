import Foundation

/// A bot game still being played, kept in its row after every move so
/// quitting and coming back picks it up (AppState+BotSave).
struct BotGameRecord: Codable, Equatable {
    let bot: BotLevel
    let youPlayWhite: Bool
    let clock: MatchClock
    let colourChoice: PlayColour
    /// Seconds left after the last move.
    var whiteLeft: Double
    var blackLeft: Double
    /// When the side to move started thinking: on your move your clock runs
    /// from here, even while the app is closed.
    var turnStarted: Date
    var botMoves: Int
}
