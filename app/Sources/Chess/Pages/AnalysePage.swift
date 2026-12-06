import SwiftUI

/// Analyse: the game on the board with the engine, its review and its moves.
struct AnalysePage: View {
    var body: some View {
        BoardPage { GameCards() }
    }
}

/// The cards for a game on the board: the engine, the review and the idea
/// behind the move once there is one, the moves and the step buttons.
/// The Play page shows them under its match card.
struct GameCards: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 10) {
            EngineCard()
            if !state.tree.mainline.isEmpty, state.headline != nil || !state.review.nodes.isEmpty {
                ReviewCard()
                IdeaCard()
            }
            MovesCard()
            NavBar()
        }
    }
}
