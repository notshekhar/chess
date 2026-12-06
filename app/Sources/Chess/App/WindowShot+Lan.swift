import Foundation

/// CHESS_SHOT_LAN=lobby|challenge|game|over: the Local page with a second app
/// ("Rahul") on loopback, no Bonjour (so macOS isn't asked for network
/// access): listed, then challenging you, then a game after 1.e4 e5, then Rahul resigning.
/// Point CHESS_HOME at a temp folder: accepting saves the game.
extension WindowShot {
    /// Kept for the run: the second app.
    private static var other: LanNetwork?

    static func showLocal(_ step: String, _ state: AppState) async {
        let me = LanNetwork(id: "shot-me", name: "Shekhar's MacBook Pro", port: 0, discovery: false)
        let rahul = LanNetwork(id: "shot-rahul", name: "Rahul's MacBook Air", port: 0, discovery: false)
        other = rahul
        AppState.lan = me
        state.wireLan()
        me.setVisible(true)
        rahul.setVisible(true)
        state.open(.local)
        await wait { me.port != nil && rahul.port != nil }
        guard let port = me.port else { return }
        rahul.connect(host: "127.0.0.1", port: port)
        await wait { me.isConnected("shot-rahul") }
        guard step != "lobby" else { return }
        rahul.send(.challenge(gameID: "shot", minutes: 10, increment: 0, challengerWhite: false), to: "shot-me")
        await wait { !state.incomingChallenges.isEmpty }
        guard step == "game" || step == "over", let challenge = state.incomingChallenges.first else { return }
        state.acceptChallenge(challenge)
        state.play("e2e4")
        await wait { state.tree.mainline.count == 1 }
        rahul.send(.move(gameID: "shot", number: 2, uci: "e7e5", clockLeft: 596), to: "shot-me")
        await wait { state.tree.mainline.count == 2 }
        guard step == "over" else { return }
        rahul.send(.resign(gameID: "shot"), to: "shot-me")
        await wait { state.match?.outcome != nil }
    }

    private static func wait(_ ready: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while !ready(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(100)) }
    }
}
