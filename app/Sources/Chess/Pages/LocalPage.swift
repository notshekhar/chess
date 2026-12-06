import SwiftUI

/// Play someone on this network, on Local's own board: the people here
/// (LocalLobby) until a game starts, then the game; a finished game from the
/// list shows what it was, with Review.
struct LocalPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        BoardPage {
            Group {
                if state.localSession != nil, let match = state.match {
                    GameColumn { MatchCard(match: match) }
                } else if state.boardIsBackdrop {
                    LocalLobby()
                } else {
                    GameColumn { HistoryCard(kind: .local) }
                }
            }
            .transition(.opacity)
        } overBoard: {
            if let start = state.confetti { Confetti(start: start) }
            GameOverCard()
        }
    }
}
