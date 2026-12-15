import Foundation

/// What two Chess apps on one network say to each other: one JSON object
/// per line over TCP. Every game message names its game, so a message for
/// a game that's over (or another game) is simply ignored.
enum LanMessage: Codable, Equatable {
    /// The first thing each side says on a new connection.
    case hello(id: String, name: String, version: Int)
    /// `challengerWhite` is already decided (a random colour is picked by the challenger).
    case challenge(gameID: String, minutes: Int, increment: Int, challengerWhite: Bool)
    case accept(gameID: String)
    case decline(gameID: String)
    case cancel(gameID: String)
    case busy(gameID: String)
    /// Move `number` of the game (1 is White's first), with the mover's clock after it.
    case move(gameID: String, number: Int, uci: String, clockLeft: Double?)
    case drawOffer(gameID: String, number: Int)
    case drawAnswer(gameID: String, accepted: Bool)
    case resign(gameID: String)
    /// The sender gives the other player `seconds` more on their clock.
    case giveTime(gameID: String, seconds: Int)
    case abort(gameID: String)
    /// A clock ran out: the sender's own, or the other's, claimed.
    case flag(gameID: String, loserWhite: Bool)
    /// The sender put the game aside (opened another on its board): pause
    /// until its sync comes.
    case away(gameID: String)
    /// After a reconnect, or coming back to the game: the sender's whole
    /// game, to catch up from.
    case sync(LanSync)
    /// Keeps a quiet connection known to be alive.
    case ping

    /// Bumped when messages change shape; apps on different versions can't play.
    /// 2: giveTime (an app on 1 would drop it, and the clocks would disagree).
    static let version = 2

    var gameID: String? {
        switch self {
        case .challenge(let id, _, _, _), .accept(let id), .decline(let id), .cancel(let id), .busy(let id),
             .move(let id, _, _, _), .drawOffer(let id, _), .drawAnswer(let id, _), .resign(let id), .giveTime(let id, _),
             .abort(let id), .flag(let id, _), .away(let id):
            id
        case .sync(let sync): sync.gameID
        case .hello, .ping: nil
        }
    }

    func encodedLine() -> Data {
        var data = (try? JSONEncoder().encode(self)) ?? Data()
        data.append(0x0A)
        return data
    }
}

/// One side's view of a game, sent after a reconnect.
struct LanSync: Codable, Equatable {
    let gameID: String
    let moves: [String] // UCI, from the start
    let whiteLeft: Double
    let blackLeft: Double
    /// "1-0", "0-1", "1/2-1/2" once it ended there, with how; nil while it runs.
    let result: String?
    let how: String?
}

/// Cuts a byte stream into lines: TCP hands over whatever arrived, which may
/// be half a message or several.
struct LineBuffer {
    private var pending = Data()
    /// A line this long is no message of ours; the connection is dropped.
    static let limit = 1 << 20

    /// Adds bytes and returns the whole lines now complete; nil if the
    /// stream went past the limit without a line end.
    mutating func append(_ bytes: Data) -> [Data]? {
        pending.append(bytes)
        var lines: [Data] = []
        while let end = pending.firstIndex(of: 0x0A) {
            lines.append(pending[pending.startIndex..<end])
            pending = Data(pending[pending.index(after: end)...])
        }
        return pending.count > Self.limit ? nil : lines
    }
}
