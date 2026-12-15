import SwiftUI

/// The board tab: this app's own game, with the engine's view (which engine,
/// how deep, Go deeper), both clocks,
/// the moves to step through, and a way to hand the game to the window.
struct MenuBoardTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 10) {
            header
            engineRow
            player(white: state.flipped)
            HStack(spacing: 8) {
                BoardView(size: MenuApp.boardSize)
                EvalBar(height: MenuApp.boardSize)
            }
            player(white: !state.flipped)
            MenuMoveControls()
        }
        .onAppear(perform: state.leavePuzzlesForAnalysis)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(state.shownLines.lines.first?.score.label ?? "…")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.chipText)
                .frame(width: 46, height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.chip))
            VStack(alignment: .leading, spacing: 1) {
                Text(state.boardTitle).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(state.liveLines.first?.san.prefix(6).joined(separator: " ") ?? (state.engineName ?? "Starting engine…"))
                    .font(Theme.ui(11)).foregroundStyle(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
            // The engine card's settings: how many lines, arrows for each, on/off.
            if state.live.enabled { LineCountMenu() }
            Switch(isOn: Binding(get: { state.live.enabled }, set: { state.setEngine($0) }))
                .help("Engine on/off (Space)")
        }
    }

    /// Which engine is searching and how deep it has got, as on the window's engine card.
    private var engineRow: some View {
        HStack(spacing: 6) {
            Text(state.searchingName ?? state.engineProblem ?? "Starting engine…")
                .font(Theme.ui(11, .semibold)).foregroundStyle(state.engineProblem == nil ? Theme.text : Theme.fail).lineLimit(1)
            Text(state.searchStatus).font(Theme.ui(11)).foregroundStyle(Theme.dim).monospacedDigit().lineLimit(1)
            Spacer(minLength: 0)
            GoDeeperChip()
        }
        .frame(height: 20)
    }

    /// A player's name with their clock on the right, above or below the board.
    private func player(white: Bool) -> some View {
        HStack(spacing: 6) {
            Text(white ? state.whiteName : state.blackName)
                .font(Theme.ui(11.5, .medium)).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 0)
            ClockFace(white: white, compact: true)
        }
        .padding(.trailing, EvalBar.width + 8)
    }
}
