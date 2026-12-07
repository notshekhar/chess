import SwiftUI

/// The Stockfish card, after the site's analysis board: the eval chip, the
/// engine's name and depth with "Go deeper", a line count and an on/off
/// switch, then the engine's lines. Clicking a move in a line plays up to it.
struct EngineCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if state.live.enabled { lines }
        }
        .card(padding: 12)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(chipText)
                .font(.system(size: 14, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.chipText)
                .frame(width: 50, height: 40)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.chip))
            VStack(alignment: .leading, spacing: 4) {
                Text(state.searchingName ?? state.engineProblem ?? "Starting engine…")
                    .font(Theme.ui(13, .semibold)).foregroundStyle(state.engineProblem == nil ? Theme.text : Theme.fail)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(depthText).font(Theme.ui(11)).foregroundStyle(Theme.dim).monospacedDigit()
                    if state.live.enabled, state.position?.isOver == false, state.canGoDeeper {
                        Button { state.goDeeper() } label: {
                            Label("Go deeper", systemImage: "plus").font(Theme.ui(11, .medium))
                        }
                        .buttonStyle(ChipButtonStyle())
                        .help("Search to depth \(state.depths.deeper)")
                    }
                }
            }
            Spacer(minLength: 0)
            if state.live.enabled {
                LineCountMenu()
            } else {
                HStack(spacing: 6) {
                    Text("Eval bar").font(Theme.ui(11, .medium)).foregroundStyle(Theme.dim)
                    Switch(isOn: Binding(get: { state.evalBarOnly }, set: { state.setEvalBarOnly($0) }))
                }
                .help("Keep the eval bar moving with the engine off: no lines, no arrows (⇧⌘B)")
            }
            Switch(isOn: Binding(get: { state.live.enabled }, set: { state.setEngine($0) }))
                .help("Engine on/off (Space)")
        }
    }

    /// A finished game shows its result; there's no search to wait for.
    private var chipText: String {
        guard state.live.enabled else { return "–" }
        if state.position?.isOver == true { return state.barScore.label }
        return state.shownLines.lines.first?.score.label ?? "…"
    }

    private var depthText: String {
        if let over = state.position?.status, !over.isEmpty { return over.capitalized }
        guard let depth = state.liveDepth else {
            if state.live.enabled { return "Thinking…" }
            return state.engineRunning ? "Off · bar only" : "Off"
        }
        return "Depth \(depth)"
    }

    /// One slot per requested line, filled or not, so the card never changes height.
    private var lines: some View {
        let shown = state.shownLines
        return VStack(spacing: 6) {
            ForEach(0..<state.live.lineCount, id: \.self) { slot in
                if slot < shown.lines.count, !(state.position?.isOver ?? false) {
                    EngineLineRow(line: shown.lines[slot], startNumber: startNumber, whiteToMove: state.position?.whiteToMove ?? true)
                        .opacity(shown.stale ? 0.4 : 1)
                        .allowsHitTesting(!shown.stale)
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(Theme.well).frame(height: EngineLineRow.height)
                }
            }
        }
    }

    private var startNumber: Int {
        Int(state.fen.split(separator: " ").last ?? "1") ?? 1
    }
}

/// One principal variation: a small eval chip, then the moves.
private struct EngineLineRow: View {
    @Environment(AppState.self) private var state
    static let height: CGFloat = 30
    let line: LiveLine
    let startNumber: Int
    let whiteToMove: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(line.score.label)
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(line.cp >= 0 ? Theme.chipText : Theme.text)
                .frame(width: 40, height: 18)
                .background(RoundedRectangle(cornerRadius: 4).fill(line.cp >= 0 ? Theme.chip : Color(hex: 0x3a3a3a)))
            moves
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.well))
    }

    private var moves: some View {
        var text = AttributedString()
        for (i, san) in line.san.prefix(14).enumerated() {
            let white = (i % 2 == 0) == whiteToMove
            let number = startNumber + (i + (whiteToMove ? 0 : 1)) / 2
            if white { text += AttributedString("\(number). ") } else if i == 0 { text += AttributedString("\(number)… ") }
            var move = AttributedString(san + " ")
            move.link = URL(string: "chess-pv:\(i)")
            move.foregroundColor = Theme.text
            text += move
        }
        return Text(text)
            .font(Theme.ui(11.5))
            .foregroundStyle(Theme.dim)
            .lineLimit(1)
            .truncationMode(.tail)
            .environment(\.openURL, OpenURLAction { url in
                if let index = Int(url.absoluteString.dropFirst("chess-pv:".count)) { state.playLine(line.pv, through: index) }
                return .handled
            })
    }
}

/// The slider icon: how many engine lines to show, and whether each gets an arrow.
struct LineCountMenu: View {
    @Environment(AppState.self) private var state
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: { Image(systemName: "slider.horizontal.3") }
            .buttonStyle(IconButtonStyle())
            .help("Engine lines")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LINES").font(Theme.caps(9.5)).tracking(1).foregroundStyle(Theme.faint).padding(.horizontal, 8).padding(.bottom, 2)
                    ForEach(1...5, id: \.self) { n in
                        Button { state.setLineCount(n); open = false } label: {
                            HStack {
                                Text("\(n) line\(n == 1 ? "" : "s")")
                                Spacer()
                                if state.live.lineCount == n { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                            }
                            .frame(width: 176)
                        }
                        .buttonStyle(MenuRowStyle())
                    }
                    Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 6)
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Arrows for every line").font(Theme.ui(12)).foregroundStyle(Theme.text)
                            Text("2nd to 5th best, numbered").font(Theme.ui(10.5)).foregroundStyle(Theme.faint)
                        }
                        Spacer(minLength: 0)
                        Switch(isOn: Binding(get: { state.lineArrows }, set: { state.setLineArrows($0) }))
                    }
                    .padding(.horizontal, 8)
                    .help("Show each engine line's move on the board, not just the best (⇧⌘A)")
                }
                .padding(8)
                .background(Theme.card)
            }
    }
}

/// A small dark pill, like the site's "+ Go deeper".
struct ChipButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 7).frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(configuration.isPressed ? Theme.line : hovering ? Color(hex: 0x3a3a3a) : Theme.raised))
            .onHover { hovering = $0 }
            .animation(Theme.snap, value: hovering)
            .pointerCursor()
    }
}

/// A row in a custom menu.
struct MenuRowStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(12))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 8).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering || configuration.isPressed ? Theme.raised : .clear))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerCursor()
    }
}
