import Foundation

/// A bot, as chess-engine lists them: weakest first, each with its rating.
struct BotLevel: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let rating: Int
    let blurb: String
}

/// The bot's answer: its move, and how long to let its clock run before playing it.
struct BotMove: Codable {
    let uci: String
    let thinkMs: Int
}

/// A clock setting, "3+2": minutes for the game plus seconds added per move.
struct MatchClock: Hashable {
    let minutes: Int
    let increment: Int

    var base: Double { Double(minutes * 60) }
    var label: String { "\(minutes)+\(increment)" }
    /// The PGN TimeControl tag, which the clocks and move times read back.
    var tag: String { "\(minutes * 60)+\(increment)" }

    static let presets: [MatchClock] = [
        .init(minutes: 1, increment: 0), .init(minutes: 2, increment: 1), .init(minutes: 3, increment: 0), .init(minutes: 3, increment: 2),
        .init(minutes: 5, increment: 0), .init(minutes: 10, increment: 0), .init(minutes: 10, increment: 15), .init(minutes: 15, increment: 10),
        .init(minutes: 30, increment: 0),
    ]
}

/// Which side you take; random picks when the game starts.
enum PlayColour: String, CaseIterable, Hashable {
    case white, random, black
}

/// A game against a bot, from the first move to the result. The tree holds
/// the moves; this holds whose clock is running and how the game ended.
struct Match: Equatable {
    let id = UUID()
    let bot: BotLevel
    let youPlayWhite: Bool
    let clock: MatchClock
    /// The colour you asked for, so a rematch asks again (random stays random).
    let colourChoice: PlayColour
    /// Seconds left after the last move, White's and Black's.
    var whiteLeft: Double
    var blackLeft: Double
    /// When the side to move started thinking.
    var turnStarted = Date()
    /// The last move of the game; you can look back, but only move from here.
    var tip = GameTree.root
    var botMoves = 0
    var outcome: Outcome?
    /// The game-over card was closed (or Review chosen).
    var cardDismissed = false

    struct Outcome: Equatable {
        let result: String       // "1-0", "0-1", "1/2-1/2"
        let termination: String  // the PGN tag: "Shekhar won on time"
        let summary: String      // what the match card says
    }

    init(bot: BotLevel, youPlayWhite: Bool, clock: MatchClock, colourChoice: PlayColour) {
        self.bot = bot
        self.youPlayWhite = youPlayWhite
        self.clock = clock
        self.colourChoice = colourChoice
        whiteLeft = clock.base
        blackLeft = clock.base
    }

    var isRunning: Bool { outcome == nil }

    func timeLeft(white: Bool) -> Double { white ? whiteLeft : blackLeft }

    mutating func setTimeLeft(_ seconds: Double, white: Bool) {
        if white { whiteLeft = seconds } else { blackLeft = seconds }
    }
}
