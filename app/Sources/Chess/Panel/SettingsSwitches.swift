import SwiftUI

/// The settings page's switches, below the board, pieces and sounds:
/// what plays, what the engine shows and how the review reads. Each applies
/// to the window and the menu bar app alike.
struct GeneralSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "GENERAL")
            SettingRow(title: "Sounds", on: state.soundEnabled) { state.toggleSound() }
        }
    }
}

struct EngineSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "ENGINE")
            SettingRow(title: "Engine on the board", on: state.live.enabled) { state.setEngine(!state.live.enabled) }
            SettingRow(title: "Eval bar with the engine off", on: state.evalBarOnly) { state.setEvalBarOnly(!state.evalBarOnly) }
            HStack {
                Text("Lines").font(Theme.ui(12.5)).foregroundStyle(Theme.text)
                Spacer()
                LineCountPicker()
            }
            SettingRow(title: "Arrows for every line", on: state.lineArrows) { state.setLineArrows(!state.lineArrows) }
            SectionTitle(title: "DEPTH").padding(.top, 8)
            DepthRow(title: "Search to", value: state.depths.engine, range: EngineDepths.liveRange) { state.depths.with(engine: $0) }
            DepthRow(title: "Go deeper to", value: state.depths.deeper,
                     range: (state.depths.engine + 1)...EngineDepths.deeperRange.upperBound) { state.depths.with(deeper: $0) }
            DepthRow(title: "Eval bar only", value: state.depths.evalBar, range: EngineDepths.liveRange) { state.depths.with(evalBar: $0) }
            Hint("How many moves ahead (plies) Stockfish looks before it stops: 18 is strong and quick. Each step deeper takes roughly twice as long. The eval bar's depth is used when the engine is off and only the bar searches.")
        }
    }
}

struct ReviewSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: "REVIEW")
            DepthRow(title: "Review depth", value: state.depths.review, range: EngineDepths.reviewRange) { state.depths.with(review: $0) }
            Hint("Deeper reviews judge moves more surely but take longer: a 90-move game took 10 s at 14, 32 s at 18 and over 2 minutes at 22. Games already reviewed keep their review; ↻ on the review card redoes it at this depth.")
            SettingRow(title: "Show book moves", on: state.showBookMoves) { state.setShowBookMoves(!state.showBookMoves) }
                .padding(.top, 6)
            Hint("Moves still in a known opening (Lichess's list of named openings) read as Book. Off, they're graded like any other move.")
        }
    }
}

/// A titled depth, set for every board as it changes.
private struct DepthRow: View {
    @Environment(AppState.self) private var state
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let change: (Int) -> EngineDepths

    var body: some View {
        HStack {
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.text)
            Spacer()
            DepthStepper(value: value, range: range) { state.setDepths(change($0)) }
        }
    }
}

/// A titled switch.
private struct SettingRow: View {
    let title: String
    let on: Bool
    let flip: () -> Void

    var body: some View {
        HStack {
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.text)
            Spacer()
            Switch(isOn: Binding(get: { on }, set: { if $0 != on { flip() } }))
        }
    }
}

/// One to five engine lines, as a row of small chips.
private struct LineCountPicker: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { n in
                let chosen = state.live.lineCount == n
                Button { state.setLineCount(n) } label: {
                    Text("\(n)").font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(chosen ? Theme.text : Theme.faint)
                        .frame(width: 24, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(chosen ? Theme.raised : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.well))
    }
}
