import SwiftUI

/// Playing people on this network: being visible, the people found, and
/// challenges both ways. The window's board owns all of it. Moves, draws and
/// endings are AppState+LanPlay; picking a game up again is AppState+LanResume.
extension AppState {
    /// This app on the network, for the app's whole life.
    /// Swapped for one on loopback by the self-check.
    static var lan = LanNetwork(id: LanIdentity.id, name: LanIdentity.name)
    var lan: LanNetwork { Self.lan }

    /// How often challenges are expired and a missing opponent looked for.
    private static let lanTick: Duration = .seconds(1)
    /// Seconds between tries to reach an opponent who dropped off.
    private static let reachEvery: TimeInterval = 3

    /// Wires the network to this board and, if you left it on, puts you back on the network.
    func startLan() {
        wireLan()
        if UserDefaults.standard.bool(forKey: "lanVisible") { lan.setVisible(true) }
        watchLan()
    }

    /// What arrives on the network comes to this board.
    func wireLan() {
        lan.onMessage = { [weak self] id, message in self?.received(message, from: id) }
        lan.onLinkChange = { [weak self] id, up in self?.linkChanged(id, up: up) }
    }

    func setLanVisible(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "lanVisible")
        if !on {
            if let outgoingChallenge { cancelChallenge(outgoingChallenge) }
            incomingChallenges.forEach(declineChallenge)
        }
        lan.setVisible(on)
    }

    func renameOnLan(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        LanIdentity.name = trimmed
        lan.myName = LanIdentity.name
    }

    /// A local game is being played on the board right now.
    var localGameRunning: Bool { localSession != nil && match(on: .local)?.isRunning == true }

    /// It's your move in the local game, whichever page is up.
    var yourLocalMove: Bool {
        let local = board(of: .local)
        guard localSession != nil, let match = local.match, match.isRunning else { return false }
        return local.tree.whiteToMove(match.tip) == match.youPlayWhite
    }

    /// Everyone to list: found on the network, and anyone connected by address.
    var lanPeople: [LanPerson] {
        let found = lan.peers.map { LanPerson(id: $0.id, name: $0.name) }
        let typedIn = lan.connected.filter { id in !found.contains { $0.id == id } }
            .map { LanPerson(id: $0, name: lan.name(of: $0) ?? "Chess") }
        return found + typedIn.sorted { $0.name < $1.name }
    }

    // MARK: Challenges

    /// Challenges a person with the chosen clock and colour.
    func challenge(_ person: LanPerson) {
        challenge(person, clock: lanClock, youPlayWhite: lanColour.resolved())
    }

    /// Sent at once if a link is open; else once the link comes up.
    func challenge(_ person: LanPerson, clock: MatchClock, youPlayWhite: Bool) {
        guard lan.isVisible, outgoingChallenge == nil, !localGameRunning else { return }
        outgoingChallenge = LanChallenge(gameID: UUID().uuidString, person: person, clock: clock,
                                         challengerWhite: youPlayWhite, fromMe: true)
        if lan.isConnected(person.id) {
            sendChallenge()
        } else {
            lan.reach(person.id, lastAddress: lan.address(of: person.id))
        }
    }

    private func sendChallenge() {
        guard let c = outgoingChallenge else { return }
        lan.send(.challenge(gameID: c.gameID, minutes: c.clock.minutes, increment: c.clock.increment,
                            challengerWhite: c.challengerWhite), to: c.person.id)
    }

    func cancelChallenge(_ c: LanChallenge) {
        lan.send(.cancel(gameID: c.gameID), to: c.person.id)
        if outgoingChallenge?.gameID == c.gameID { outgoingChallenge = nil }
    }

    func acceptChallenge(_ c: LanChallenge) {
        guard !localGameRunning, lan.send(.accept(gameID: c.gameID), to: c.person.id) else {
            notice = "\(c.person.name) isn't reachable any more."
            incomingChallenges.removeAll { $0.gameID == c.gameID }
            return
        }
        incomingChallenges.removeAll { $0.gameID == c.gameID }
        if let mine = outgoingChallenge { cancelChallenge(mine) }
        startLocalGame(c)
    }

    func declineChallenge(_ c: LanChallenge) {
        lan.send(.decline(gameID: c.gameID), to: c.person.id)
        incomingChallenges.removeAll { $0.gameID == c.gameID }
    }

    // MARK: What arrives

    private func received(_ message: LanMessage, from id: String) {
        switch message {
        case .challenge(let gameID, let minutes, let increment, let white):
            receivedChallenge(LanChallenge(gameID: gameID, person: LanPerson(id: id, name: lan.name(of: id) ?? "Someone"),
                                           clock: MatchClock(minutes: minutes, increment: increment),
                                           challengerWhite: white, fromMe: false))
        case .accept(let gameID):
            guard let c = outgoingChallenge, c.gameID == gameID, c.person.id == id else { return }
            outgoingChallenge = nil
            startLocalGame(c)
        case .decline(let gameID), .busy(let gameID):
            guard let c = outgoingChallenge, c.gameID == gameID else { return }
            outgoingChallenge = nil
            if case .busy = message { notice = "\(c.person.name) is in a game." } else { notice = "\(c.person.name) declined." }
        case .cancel(let gameID):
            incomingChallenges.removeAll { $0.gameID == gameID }
        default:
            // The game is Local's, whichever page is up.
            onBoard(.local) { receivedGameMessage(message, from: id) }
        }
    }

    private func receivedChallenge(_ c: LanChallenge) {
        if localGameRunning {
            lan.send(.busy(gameID: c.gameID), to: c.person.id)
            return
        }
        guard lan.version(of: c.person.id) == LanMessage.version else { return declineChallenge(c) }
        // Both challenged at once: the lower id's challenge stands on both sides.
        if let mine = outgoingChallenge, mine.person.id == c.person.id {
            if LanChallenge.mineStands(myID: lan.myID, theirID: c.person.id) { return declineChallenge(c) }
            outgoingChallenge = nil
        }
        incomingChallenges.removeAll { $0.person.id == c.person.id }
        incomingChallenges.append(c)
        if soundEnabled { sounds.play(.gameStart) }
        if page != .local { notice = "\(c.person.name) challenges you: open Local (⌘4) to answer." }
    }

    private func linkChanged(_ id: String, up: Bool) {
        if up, outgoingChallenge?.person.id == id { sendChallenge() }
        if !up { incomingChallenges.removeAll { $0.person.id == id } }
        onBoard(.local) { localLinkChanged(id, up: up) }
    }

    // MARK: Starting

    /// The game starts on Local's board, and Local comes up to play it.
    private func startLocalGame(_ c: LanChallenge) {
        incomingChallenges.forEach { lan.send(.busy(gameID: $0.gameID), to: $0.person.id) }
        incomingChallenges = []
        turn(to: .local)
        let record = LocalGameRecord(gameID: c.gameID, opponent: c.person, youPlayWhite: c.youPlayWhite, clock: c.clock,
                                     whiteLeft: c.clock.base, blackLeft: c.clock.base, lastAddress: lan.address(of: c.person.id))
        beginMatch(Match(opponent: .person(c.person), youPlayWhite: c.youPlayWhite, clock: c.clock,
                         colourChoice: c.youPlayWhite ? .white : .black),
                   tags: localTags(record))
        localSession = LocalSession(record: record, rowID: nil, present: true)
        lan.busy = true
        saveLocalGame(title: "vs \(c.person.name)")
        if soundEnabled { sounds.play(.gameStart) }
    }

    private func localTags(_ record: LocalGameRecord) -> [String: String] {
        let you = lan.myName, them = record.opponent.name
        return [
            "Event": Self.localEvent, "Site": "Local network", "Date": Self.pgnDate.string(from: Date()), "Result": "*",
            "White": record.youPlayWhite ? you : them, "Black": record.youPlayWhite ? them : you,
            "TimeControl": record.clock.tag,
        ]
    }

    static let localEvent = "Local game"

    // MARK: Housekeeping

    /// Expires challenges nobody answered and keeps looking for an opponent who dropped off.
    private func watchLan() {
        Task {
            var lastReach = Date.distantPast
            while true {
                try? await Task.sleep(for: Self.lanTick)
                expireChallenges()
                if let session = localSession, !session.present, lan.isVisible,
                   Date().timeIntervalSince(lastReach) >= Self.reachEvery {
                    lastReach = Date()
                    lan.reach(session.record.opponent.id, lastAddress: session.record.lastAddress)
                }
            }
        }
    }

    private func expireChallenges() {
        if let c = outgoingChallenge, c.expired() {
            cancelChallenge(c)
            notice = "No answer from \(c.person.name)."
        }
        incomingChallenges.removeAll { $0.expired() }
    }
}
