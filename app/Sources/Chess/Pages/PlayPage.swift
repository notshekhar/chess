import SwiftUI

/// Play a bot: the bot picker until a game starts, then the game with its
/// clocks and card; a win throws confetti and the ending's card lands on the board.
struct PlayPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        BoardPage {
            if state.showBotPicker || state.match == nil {
                BotPicker().transition(.opacity)
            } else if let match = state.match {
                VStack(spacing: 10) {
                    MatchCard(match: match)
                    GameCards()
                }
                .transition(.opacity)
            }
        } overBoard: {
            if let start = state.confetti { Confetti(start: start) }
            GameOverCard()
        }
    }
}
