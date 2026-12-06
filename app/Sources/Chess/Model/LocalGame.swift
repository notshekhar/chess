import Foundation

/// A person on this network: their app's id (stable across launches) and name.
struct LanPerson: Codable, Equatable, Hashable {
    let id: String
    let name: String
}

/// A challenge made or received, waiting for an answer.
struct LanChallenge: Identifiable, Equatable {
    let gameID: String
    let person: LanPerson
    let clock: MatchClock
    /// Decided by the challenger, so both apps agree on the colours.
    let challengerWhite: Bool
    let fromMe: Bool
    var sent = Date()

    var id: String { gameID }
    var youPlayWhite: Bool { fromMe ? challengerWhite : !challengerWhite }

    /// How long a challenge waits for an answer.
    static let lifetime: TimeInterval = 60

    func expired(at now: Date = Date()) -> Bool { now.timeIntervalSince(sent) > Self.lifetime }

    /// Both apps challenged each other at once: the challenge from the lower
    /// id stands, and both apps work that out the same way.
    static func mineStands(myID: String, theirID: String) -> Bool { myID < theirID }
}

/// What a local game keeps beside its moves: who it's against, your colour
/// and the clocks, so it can be picked up again after the app quits.
struct LocalGameRecord: Codable, Equatable {
    let gameID: String
    let opponent: LanPerson
    let youPlayWhite: Bool
    let clock: MatchClock
    var whiteLeft: Double
    var blackLeft: Double
    /// Where the other app was last reached ("192.168.1.9:47123"), to find it
    /// again when Bonjour can't.
    var lastAddress: String?
}

/// A draw offered and not answered yet. Any move answers it: no.
enum DrawOffer: Equatable { case byYou, byThem }

/// The local game on the board, beside its Match: the saved record and row,
/// whether the other player is on this game now, and a draw on offer.
struct LocalSession: Equatable {
    var record: LocalGameRecord
    var rowID: Int64?
    /// The other player is on this game: their app is connected and its
    /// sync has come. Their clocks run only while this holds.
    var present: Bool
    var drawOffer: DrawOffer?
    /// When the other player left; the game can be claimed after `claimWait`.
    var awaySince: Date?
    /// The two apps' games went different ways; only Abort is left.
    var split = false
    /// How the game ended ("resignation", "time"…), for a sync to the other app.
    var endedHow: String?
    /// Moves from the other app's sync are being played; another sync waits.
    var catchingUp = false

    /// How long you wait for an opponent who left before you can claim the game.
    static let claimWait: TimeInterval = 60

    func canClaim(at now: Date = Date()) -> Bool {
        guard !present, let awaySince else { return false }
        return now.timeIntervalSince(awaySince) >= Self.claimWait
    }
}

/// Two apps' move lists for one game after a reconnect, compared.
enum MoveListMatch: Equatable {
    case same
    /// Their list goes on past ours: these moves are played here.
    case theyAreAhead([String])
    /// Ours goes on past theirs: they catch up from our list.
    case weAreAhead
    /// The lists disagree before either ends.
    case split

    static func compare(mine: [String], theirs: [String]) -> MoveListMatch {
        guard zip(mine, theirs).allSatisfy(==) else { return .split }
        if theirs.count > mine.count { return .theyAreAhead(Array(theirs[mine.count...])) }
        return theirs.count < mine.count ? .weAreAhead : .same
    }
}

/// This app's id and name on the network, kept across launches.
enum LanIdentity {
    static var id: String {
        if let id = UserDefaults.standard.string(forKey: "lanID") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "lanID")
        return id
    }

    static var name: String {
        get {
            UserDefaults.standard.string(forKey: "lanName").flatMap { $0.isEmpty ? nil : $0 }
                ?? Host.current().localizedName ?? "Chess"
        }
        set { UserDefaults.standard.set(newValue, forKey: "lanName") }
    }
}
