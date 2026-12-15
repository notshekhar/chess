import Foundation

/// Giving the other player more time in a local game, as Lichess's "+15
/// seconds" does: added to their clock on both apps at once. Their app is
/// the judge of their own clock, so their next move's reading carries it on.
extension AppState {
    /// What you can give, in seconds: a minute, two or five.
    static let timeGifts = [60, 120, 300]

    /// While a timed local game runs with both players here.
    var canGiveTime: Bool {
        guard localGameRunning, let match = match(on: .local), let session = localSession else { return false }
        return match.clock.isTimed && !match.isPaused && session.present && !session.split
    }

    func giveTime(_ seconds: Int) {
        guard canGiveTime, Self.timeGifts.contains(seconds), let match, let gameID = localSession?.record.gameID else { return }
        addTime(seconds, white: !match.youPlayWhite)
        sendToOpponent(.giveTime(gameID: gameID, seconds: seconds))
    }

    /// Time they gave you; anything outside what the app offers is ignored.
    func receivedTime(_ seconds: Int) {
        guard localGameRunning, let match, Self.timeGifts.contains(seconds) else { return }
        addTime(seconds, white: match.youPlayWhite)
        notice = "\(opponentName) gave you \(Self.giftLabel(seconds))."
    }

    static func giftLabel(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    private func addTime(_ seconds: Int, white: Bool) {
        guard var match else { return }
        match.setTimeLeft(match.timeLeft(white: white) + Double(seconds), white: white)
        self.match = match
        saveLocalGame()
    }
}
