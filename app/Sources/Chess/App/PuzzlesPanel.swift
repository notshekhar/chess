import SwiftUI

/// The panel on Puzzles: a new puzzle or today's, then every puzzle you've
/// tried, newest first: solved or missed, its rating, and what it did to
/// yours. Clicking one tries it again (practice: the rating doesn't move).
struct PuzzlesPanel: View {
    @Environment(AppState.self) private var state
    @State private var filter = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 1) {
                PanelRow(symbol: "forward.fill", title: "Next puzzle", keys: "") { state.nextPuzzle() }
                PanelRow(symbol: "calendar", title: "Daily puzzle", keys: "") { state.dailyPuzzle() }
            }
            .padding(.horizontal, 8)
            ListTitle(symbol: "puzzlepiece", title: "Puzzles tried", count: state.puzzleProgress.history.count)
                .padding(.horizontal, 8).padding(.top, 14)
            FilterField(text: $filter, prompt: "Filter by rating").padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
            ScrollView { list.padding(.bottom, 12) }
                .scrollIndicators(.never)
        }
    }

    @ViewBuilder private var list: some View {
        let tried = state.puzzleProgress.history
        let shown = tried.filter { matches(PuzzleRow.title(of: $0), filter: filter) }
        if tried.isEmpty {
            PanelHint(text: "Puzzles you try land here, solved or not. Click one to try it again.")
        } else if shown.isEmpty {
            PanelHint(text: "No matches")
        } else {
            LazyVStack(spacing: 1) { ForEach(shown) { PuzzleRow(attempt: $0) } }
                .padding(.horizontal, 8)
        }
    }
}

/// One puzzle tried: a green or red dot, its rating, your rating's change, its age.
private struct PuzzleRow: View {
    @Environment(AppState.self) private var state
    let attempt: PuzzleAttempt
    @State private var hovering = false

    static func title(of attempt: PuzzleAttempt) -> String { "Puzzle \(attempt.puzzleRating)" }

    var body: some View {
        let open = state.puzzle?.puzzle.id == attempt.puzzleID
        HStack(spacing: 8) {
            Circle().fill(attempt.solved ? Theme.good : Theme.fail).frame(width: 8, height: 8)
            Text(Self.title(of: attempt)).font(Theme.ui(13, open ? .semibold : .regular))
                .foregroundStyle(open ? Theme.text : Color(hex: 0xd0d0d0)).lineLimit(1)
            Spacer(minLength: 4)
            Text(change).font(Theme.ui(11, .medium).monospacedDigit())
                .foregroundStyle(attempt.ratingChange > 0 ? Theme.good : attempt.ratingChange < 0 ? Theme.fail : Theme.faint)
            Text(age(attempt.at)).font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
                .frame(width: 26, alignment: .trailing)
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(open ? Theme.raised : hovering ? Theme.card : .clear))
        .contentShape(Rectangle())
        .onTapGesture { state.retryPuzzle(attempt.puzzleID) }
        .onHover { hovering = $0 }
        .pointerCursor()
        .help(attempt.solved ? "Solved · click to try it again" : "Missed · click to try it again")
    }

    private var change: String {
        attempt.ratingChange > 0 ? "+\(attempt.ratingChange)" : attempt.ratingChange < 0 ? "−\(-attempt.ratingChange)" : "0"
    }
}
