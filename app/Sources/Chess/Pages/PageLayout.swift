import SwiftUI

/// Both player bars and their spacing, above and below the board.
private let playerBars: CGFloat = 2 * (36 + 10)
/// The column of cards beside the board.
private let cardsWidth: CGFloat = 340
private let gap: CGFloat = 24

/// What every page is built on: the board stage (players, board, eval bar)
/// and a column of cards beside it, sized so the board is as big as the
/// window allows. A page brings its own cards and whatever sits over its
/// board (a puzzle's solved card, a bot game's ending).
struct BoardPage<Cards: View, OverBoard: View>: View {
    @ViewBuilder let cards: () -> Cards
    @ViewBuilder let overBoard: () -> OverBoard

    init(@ViewBuilder cards: @escaping () -> Cards, @ViewBuilder overBoard: @escaping () -> OverBoard = { EmptyView() }) {
        self.cards = cards
        self.overBoard = overBoard
    }

    var body: some View {
        GeometryReader { proxy in
            let board = Self.boardSize(in: proxy.size)
            HStack(alignment: .top, spacing: gap) {
                BoardStage(size: board, overBoard: overBoard)
                cards().frame(width: cardsWidth, height: board + playerBars)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static func boardSize(in size: CGSize) -> CGFloat {
        let byHeight = size.height - playerBars - 40
        let byWidth = size.width - cardsWidth - gap - EvalBar.width - 10 - 60
        return max(320, floor(min(byHeight, byWidth) / 8) * 8)
    }
}

/// The players above and below the board, and the eval bar beside it.
struct BoardStage<OverBoard: View>: View {
    @Environment(AppState.self) private var state
    let size: CGFloat
    @ViewBuilder let overBoard: () -> OverBoard

    var body: some View {
        VStack(spacing: 10) {
            PlayerBar(white: state.flipped)
            HStack(spacing: 10) {
                BoardView(size: size).overlay { overBoard() }
                EvalBar(height: size)
            }
            PlayerBar(white: !state.flipped)
        }
        .frame(width: size + 10 + EvalBar.width)
    }
}
