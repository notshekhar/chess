import SwiftUI

/// Play a bot, on Play's own board: the bot picker until a game starts, then
/// the game with its clocks and card; a finished game from the list shows
/// what it was, with Review. A win throws confetti and the ending's card lands on the board.
struct PlayPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        BoardPage {
            Group {
                if let match = state.match, match.isRunning || !state.showBotPicker {
                    GameColumn { MatchCard(match: match) }
                } else if state.showBotPicker || state.boardIsBackdrop {
                    BotPicker()
                } else {
                    GameColumn { HistoryCard(kind: .bot) }
                }
            }
            .transition(.opacity)
        } overBoard: {
            if let start = state.confetti { Confetti(start: start) }
            GameOverCard()
        }
    }
}

/// A game page's column: its game card, then the moves and the arrows to step through them.
struct GameColumn<Header: View>: View {
    @ViewBuilder let header: () -> Header

    var body: some View {
        VStack(spacing: 10) {
            header()
            MovesCard()
            NavBar()
        }
    }
}
