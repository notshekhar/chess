import Foundation

/// A bot, as chess-engine lists them: weakest first, each with its rating.
struct BotLevel: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let rating: Int
    let blurb: String
}

/// The bot's answer to a draw offer, and the score it judged by.
struct BotDrawAnswer: Codable {
    let accepts: Bool
    let score: Int
}

/// The bot's answer: its move, and how long to let its clock run before playing it.
struct BotMove: Codable {
    let uci: String
    let thinkMs: Int
}

/// A clock setting, "3+2": minutes for the game plus seconds added per
/// move. Zero minutes is a game with no clock.
struct MatchClock: Hashable, Codable {
    let minutes: Int
    let increment: Int

    static let untimed = MatchClock(minutes: 0, increment: 0)

    var isTimed: Bool { minutes > 0 }
    var base: Double { Double(minutes * 60) }
    var label: String { isTimed ? "\(minutes)+\(increment)" : "No clock" }
    /// The PGN TimeControl tag, which the clocks and move times read back
    /// ("-" is PGN's untimed game).
    var tag: String { isTimed ? "\(minutes * 60)+\(increment)" : "-" }

    static let presets: [MatchClock] = [
        .init(minutes: 1, increment: 0), .init(minutes: 2, increment: 1), .init(minutes: 3, increment: 0), .init(minutes: 3, increment: 2),
        .init(minutes: 5, increment: 0), .init(minutes: 10, increment: 0), .init(minutes: 10, increment: 15), .init(minutes: 15, increment: 10),
        .init(minutes: 30, increment: 0),
    ]
}

/// Which side you take; random picks when the game starts.
enum PlayColour: String, CaseIterable, Hashable, Codable {
    case white, random, black
}

/// Who's across the board: a bot, or a person on this network.
enum Opponent: Equatable {
    case bot(BotLevel)
    case person(LanPerson)

    var name: String {
        switch self {
        case .bot(let bot): bot.name
        case .person(let person): person.name
        }
    }
}

/// A game against a bot or a person, from the first move to the result. The
/// tree holds the moves; this holds whose clock is running and how the game ended.
struct Match: Equatable {
    let id = UUID()
    let opponent: Opponent
    let youPlayWhite: Bool
    let clock: MatchClock
    /// The colour you asked for, so a rematch asks again (random stays random).
    let colourChoice: PlayColour
    /// Seconds left after the last move, White's and Black's.
    var whiteLeft: Double
    var blackLeft: Double
    /// When the side to move started thinking.
    var turnStarted = Date()
    /// Set while the game waits for a player who dropped off the network:
    /// both clocks stand still from here until it resumes.
    var pausedAt: Date?
    /// The last move of the game; you can look back, but only move from here.
    var tip = GameTree.root
    var botMoves = 0
    /// The move a draw was offered to the bot at: once a move, as on the sites.
    var drawOfferedAt: Int?
    var outcome: Outcome?
    /// The game-over card was closed (or Review chosen).
    var cardDismissed = false

    struct Outcome: Equatable {
        let result: String       // "1-0", "0-1", "1/2-1/2"
        let termination: String  // the PGN tag: "Shekhar won on time"
        let summary: String      // what the match card says
    }

    init(opponent: Opponent, youPlayWhite: Bool, clock: MatchClock, colourChoice: PlayColour) {
        self.opponent = opponent
        self.youPlayWhite = youPlayWhite
        self.clock = clock
        self.colourChoice = colourChoice
        whiteLeft = clock.base
        blackLeft = clock.base
    }

    /// The bot, in a game against one.
    var bot: BotLevel? {
        if case .bot(let bot) = opponent { return bot }
        return nil
    }

    var isRunning: Bool { outcome == nil }
    var isPaused: Bool { pausedAt != nil }

    /// How long the side to move has been thinking (not counting a pause).
    func thinking(now: Date = Date()) -> Double {
        max(0, (pausedAt ?? now).timeIntervalSince(turnStarted))
    }

    /// Stops both clocks where they are.
    mutating func pause(now: Date = Date()) {
        guard pausedAt == nil else { return }
        pausedAt = now
    }

    /// Starts the side to move's clock again from where it stopped.
    mutating func resume(now: Date = Date()) {
        guard let pausedAt else { return }
        turnStarted = turnStarted.addingTimeInterval(now.timeIntervalSince(pausedAt))
        self.pausedAt = nil
    }

    func timeLeft(white: Bool) -> Double { white ? whiteLeft : blackLeft }

    mutating func setTimeLeft(_ seconds: Double, white: Bool) {
        if white { whiteLeft = seconds } else { blackLeft = seconds }
    }
}
