import SwiftUI

/// Puzzles, in place of the cards beside the board: your rating and streak,
/// the level's path, what to do now, the theme, and the buttons.
struct PuzzlePanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            PuzzleStats(progress: state.puzzleProgress, change: state.puzzle?.ratingChange)
            PuzzlePath(progress: state.puzzleProgress, current: state.puzzle?.puzzle.id) { state.retryPuzzle($0) }
                .frame(maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            PuzzleStatus(session: state.puzzle)
            ThemePicker()
            PuzzleActions()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .card(padding: 14)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "puzzlepiece.fill").foregroundStyle(Theme.accentSoft)
            Text("Puzzles").font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text)
            Spacer()
            Button { state.dailyPuzzle() } label: { Image(systemName: "calendar") }
                .buttonStyle(IconButtonStyle()).help("Today's puzzle")
            StartOverButton()
        }
    }
}

/// What you can do now: hint, solution, restart and skip while solving;
/// restart, analyse and next once it's over. The panel and the menu bar's
/// Puzzles tab share it.
struct PuzzleActions: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let session = state.puzzle, session.isOver {
            HStack(spacing: 6) {
                restartButton
                Button { state.analysePuzzle() } label: { Label("Analyse", systemImage: "magnifyingglass") }
                    .buttonStyle(FlatButtonStyle()).help("Open it on the board with the engine")
                nextButton
            }
        } else {
            HStack(spacing: 6) {
                Group {
                    Button { state.puzzleHint() } label: { Label("Hint", systemImage: "lightbulb") }
                        .help("Show the piece to move, then the move (counts as a miss)")
                    Button { state.showPuzzleSolution() } label: { Label("Solution", systemImage: "eye") }
                        .help("Play out the answer (counts as a miss)")
                }
                .buttonStyle(FlatButtonStyle())
                .disabled(state.puzzle?.phase != .solving)
                Spacer(minLength: 0)
                restartButton
                Button { state.nextPuzzle() } label: { Image(systemName: "forward.end") }
                    .buttonStyle(FlatButtonStyle()).help("Skip to another puzzle")
            }
        }
    }

    private var restartButton: some View {
        Button { state.restartPuzzle() } label: { Label("Restart", systemImage: "arrow.counterclockwise") }
            .buttonStyle(FlatButtonStyle())
            .help("Start this puzzle again from its first position (⌘R)")
            .keyboardShortcut("r")
            .disabled(state.puzzle == nil)
    }

    private var nextButton: some View {
        Button { state.nextPuzzle() } label: {
            HStack(spacing: 6) {
                Text("Next puzzle")
                Image(systemName: "arrow.right")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(FlatButtonStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
    }
}

/// Starting over wipes every result, so it asks first, in place.
private struct StartOverButton: View {
    @Environment(AppState.self) private var state
    @State private var open = false

    var body: some View {
        Button { open = true } label: { Image(systemName: "arrow.counterclockwise.circle") }
            .buttonStyle(IconButtonStyle())
            .help("Start over: reset your puzzle rating and progress")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Start over?").font(Theme.ui(13.5, .semibold)).foregroundStyle(Theme.text)
                    Text("Your puzzle rating goes back to \(String(PuzzleRating.start)), and your \(state.puzzleProgress.attempts) results, streak and path are cleared. Saved games stay.")
                        .font(Theme.ui(11.5)).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Spacer()
                        Button("Cancel") { open = false }.buttonStyle(FlatButtonStyle())
                        Button {
                            open = false
                            state.resetPuzzleProgress()
                        } label: { Text("Start over").foregroundStyle(.white) }
                            .buttonStyle(FlatButtonStyle(prominent: true))
                    }
                }
                .padding(14)
                .frame(width: 260)
                .background(Theme.card)
            }
            .disabled(state.puzzleProgress.attempts == 0)
    }
}

/// Rating (with the last puzzle's change), streak and puzzles solved.
struct PuzzleStats: View {
    let progress: PuzzleProgress
    let change: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(progress.rating))
                        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                    if let change, change != 0 {
                        Text(change > 0 ? "+\(change)" : "\(change)")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(change > 0 ? Theme.good : Theme.fail)
                    }
                }
                Text("PUZZLE RATING").font(Theme.caps(9.5)).tracking(0.8).foregroundStyle(Theme.faint)
            }
            Spacer()
            stat(symbol: "flame.fill", tint: Color(hex: 0xFF9F43), value: progress.streak, label: progress.streak == 1 ? "DAY" : "DAYS")
            stat(symbol: "checkmark.seal.fill", tint: Theme.good, value: progress.solved, label: "SOLVED")
        }
        .animation(Theme.snap, value: progress.rating)
    }

    private func stat(symbol: String, tint: Color, value: Int, label: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(tint)
                Text(String(value)).font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Theme.text)
            }
            Text(label).font(Theme.caps(9.5)).tracking(0.8).foregroundStyle(Theme.faint)
        }
    }
}

/// The coach's line: whose move it is, right, wrong, or done.
struct PuzzleStatus: View {
    let session: PuzzleSession?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(tint))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text)
                if let detail { Text(detail).font(Theme.ui(11)).foregroundStyle(Theme.dim) }
            }
            Spacer(minLength: 0)
            if let session { Text("Rated \(String(session.puzzle.rating))").font(Theme.ui(10.5, .medium).monospacedDigit()).foregroundStyle(Theme.faint) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .animation(Theme.snap, value: session?.phase)
    }

    private var side: String { session?.puzzle.solverIsWhite == false ? "Black" : "White" }

    private var title: String {
        guard let session else { return "Finding a puzzle…" }
        switch session.phase {
        case .waiting: return "Watch the opponent's move"
        case .solving: return session.step > 1 ? "Keep going" : "\(side) to move"
        case .correct: return "Correct!"
        case .wrong: return "That's not it"
        case .solved: return session.missed ? "Solved, with help" : "Solved!"
        case .failed: return "Here's the solution"
        }
    }

    private var detail: String? {
        guard let session else { return nil }
        switch session.phase {
        case .solving where session.isRetry: return "A retry: your rating stays as it is."
        case .solving: return "Find the best move."
        case .wrong: return "Try again."
        case .solved where session.missed && !session.isRetry: return "It counts as a miss this time."
        default: return nil
        }
    }

    private var symbol: String {
        switch session?.phase {
        case .correct, .solved: "checkmark"
        case .wrong, .failed: "xmark"
        case .waiting, nil: "hourglass"
        case .solving: "questionmark"
        }
    }

    private var tint: Color {
        switch session?.phase {
        case .correct, .solved: Theme.good
        case .wrong, .failed: Theme.fail
        default: Theme.accent
        }
    }
}

/// Which puzzles to get: mixed, or one theme.
private struct ThemePicker: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(PuzzleTheme.all) { theme in
                    let selected = theme.id == state.puzzleTheme
                    Text(theme.name)
                        .font(Theme.ui(11.5, .semibold))
                        .foregroundStyle(selected ? Theme.chipText : Theme.text)
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(Capsule().fill(selected ? Theme.chip : Theme.well))
                        .contentShape(Capsule())
                        .onTapGesture {
                            guard !selected else { return }
                            state.puzzleTheme = theme.id
                            state.nextPuzzle()
                        }
                        .pointerCursor()
                }
            }
        }
        .scrollIndicators(.never)
    }
}
