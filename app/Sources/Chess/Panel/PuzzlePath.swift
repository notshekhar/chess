import SwiftUI

/// The current level as a winding path of numbered tiles, climbing from the
/// bottom: ticks for solved, crosses for missed, the next one lit. The
/// whole level scrolls; a played tile opens its puzzle again, and the one
/// on the board wears a ring.
struct PuzzlePath: View {
    let progress: PuzzleProgress
    /// The puzzle on the board.
    let current: String?
    let retry: (String) -> Void

    private static let rowHeight: CGFloat = 46
    private static let tile: CGFloat = 34
    /// Room under the first tile and over the last, so their glow isn't cut.
    private static let margin: CGFloat = 8
    /// How far the path swings left and right of the middle.
    private static let swing: CGFloat = 70
    private static let tiles = 0..<PuzzleProgress.levelSize
    private static let height = tile + 2 * margin + CGFloat(PuzzleProgress.levelSize - 1) * rowHeight

    var body: some View {
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    path(width: proxy.size.width)
                }
                .scrollIndicators(.never)
                .defaultScrollAnchor(.bottom)
                .onAppear { reader.scrollTo(focus, anchor: .center) }
                .onChange(of: focus) { withAnimation(Theme.snap) { reader.scrollTo(focus, anchor: .center) } }
            }
        }
    }

    /// Tiles swing freely with `.position`, which `scrollTo` can't find, so
    /// a stack of plain rows, one per tile, gives it something to aim at.
    private func path(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(Self.tiles.reversed(), id: \.self) { i in
                Color.clear.frame(height: Self.rowHeight).id(i)
            }
        }
        .padding(.vertical, Self.margin + (Self.tile - Self.rowHeight) / 2)
        .frame(width: width, height: Self.height)
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                trail(width: width)
                ForEach(Self.tiles, id: \.self) { i in
                    tile(i).position(point(i, width: width))
                }
            }
            .animation(Theme.snap, value: progress.attempts)
        }
    }

    private var firstNumber: Int { (progress.levelNumber - 1) * PuzzleProgress.levelSize + 1 }

    /// The tile to keep in view: the puzzle on the board if it's a replay,
    /// otherwise the next one.
    private var focus: Int {
        progress.level.firstIndex { $0.id == current } ?? min(progress.level.count, PuzzleProgress.levelSize - 1)
    }

    @ViewBuilder private func tile(_ i: Int) -> some View {
        let number = firstNumber + i
        if i < progress.level.count {
            let result = progress.level[i]
            PathTile(number: number, state: result.solved ? .solved : .missed, onBoard: result.id == current)
                .contentShape(Rectangle())
                .onTapGesture { retry(result.id) }
                .pointerCursor()
                .help("Try puzzle \(number) again")
        } else {
            PathTile(number: number, state: i == progress.level.count ? .next : .ahead, onBoard: false)
        }
    }

    /// Tile i's centre: the first at the bottom, climbing and swinging along a sine.
    private func point(_ i: Int, width: CGFloat) -> CGPoint {
        CGPoint(x: width / 2 + Self.swing * sin(Double(i) * 0.8),
                y: Self.height - Self.tile / 2 - Self.margin - CGFloat(i) * Self.rowHeight)
    }

    private func trail(width: CGFloat) -> some View {
        Path { path in
            path.move(to: point(0, width: width))
            for i in Self.tiles.dropFirst() { path.addLine(to: point(i, width: width)) }
        }
        .stroke(Theme.line, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6]))
    }
}

/// One puzzle on the path: a tilted rounded tile with its number or result.
private struct PathTile: View {
    let number: Int
    let state: State
    let onBoard: Bool
    @SwiftUI.State private var hovering = false

    enum State { case solved, missed, next, ahead }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(fill)
                .frame(width: 30, height: 30)
                .rotationEffect(.degrees(45))
                .shadow(color: state == .next ? Theme.accent.opacity(0.6) : .clear, radius: 10)
            if onBoard {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Theme.text.opacity(0.85), lineWidth: 2)
                    .frame(width: 36, height: 36)
                    .rotationEffect(.degrees(45))
            }
            label
        }
        .frame(width: 44, height: 44)
        .scaleEffect(hovering && isPlayed ? 1.1 : 1)
        .animation(Theme.snap, value: hovering)
        .onHover { hovering = $0 }
    }

    private var isPlayed: Bool { state == .solved || state == .missed }

    private var fill: Color {
        switch state {
        case .solved: Theme.good
        case .missed: Theme.fail
        case .next: Theme.accent
        case .ahead: Theme.raised
        }
    }

    @ViewBuilder private var label: some View {
        switch state {
        case .solved: Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
        case .missed: Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
        case .next, .ahead:
            Text(String(number))
                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(state == .next ? .white : Theme.dim)
        }
    }
}
