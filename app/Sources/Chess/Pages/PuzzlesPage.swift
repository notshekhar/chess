import SwiftUI

/// Puzzles: the puzzle on the board, your rating and path beside it, and the
/// solved card over the board when you get it.
struct PuzzlesPage: View {
    var body: some View {
        BoardPage {
            PuzzlePanel()
        } overBoard: {
            PuzzleSolvedCard()
        }
    }
}
