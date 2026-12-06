import SwiftUI

/// The idea behind the move on the board, like the site's coach line: its
/// verdict badge, "Rd8# is best", and one sentence on what it does or, for a
/// mistake, what goes wrong (the better move is the green arrow).
struct IdeaCard: View {
    @Environment(AppState.self) private var state
    static let height: CGFloat = 62

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let ply = state.lastMove, let verdict = state.verdict(for: state.current) {
                ClassBadge(moveClass: verdict.class, size: 22).padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    (Text(ply.san).font(Theme.ui(12.5, .bold)) + Text(" " + Self.verdictPhrase(verdict.class)).font(Theme.ui(12.5)))
                        .foregroundStyle(MoveClassStyle.of(verdict.class).color)
                    Text(verdict.idea.text).font(Theme.ui(12)).foregroundStyle(Theme.text).lineLimit(2)
                }
            } else {
                Text(placeholder).font(Theme.ui(12)).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: Self.height - 24, alignment: .topLeading)
        .card(padding: 12)
    }

    private var placeholder: String {
        if state.lastMove == nil { return "Step into the game to see the idea behind each move." }
        if state.review.isRunning { return "Reviewing this move…" }
        return "This move isn't part of the reviewed game."
    }

    static func verdictPhrase(_ c: MoveClass) -> String {
        switch c {
        case .brilliant: "is brilliant"
        case .great: "is a great move"
        case .best: "is the best move"
        case .excellent: "is excellent"
        case .good: "is good"
        case .book: "is a book move"
        case .forced: "is the only move"
        case .inaccuracy: "is an inaccuracy"
        case .mistake: "is a mistake"
        case .miss: "is a miss"
        case .blunder: "is a blunder"
        }
    }
}
