import SwiftUI

/// The current level as a winding path of numbered tiles, climbing from the
/// bottom: ticks for solved, crosses for missed, the next one lit.
struct PuzzlePath: View {
    let progress: PuzzleProgress

    private static let rowHeight: CGFloat = 46
    private static let tile: CGFloat = 34
    /// How far the path swings left and right of the middle.
    private static let swing: CGFloat = 70

    var body: some View {
        GeometryReader { proxy in
            let shown = window(fitting: proxy.size.height)
            ZStack(alignment: .topLeading) {
                trail(shown, size: proxy.size)
                ForEach(shown, id: \.self) { i in
                    PathTile(number: firstNumber + i, state: state(of: i))
                        .position(point(i, in: shown, size: proxy.size))
                }
            }
            .animation(Theme.snap, value: progress.attempts)
        }
        .clipped()
    }

    private var firstNumber: Int { (progress.levelNumber - 1) * PuzzleProgress.levelSize + 1 }

    /// The tiles that fit, from two below the next puzzle upwards, so you
    /// see what's done just behind you and what's coming.
    private func window(fitting height: CGFloat) -> [Int] {
        let rows = max(1, min(PuzzleProgress.levelSize, Int((height - Self.tile) / Self.rowHeight) + 1))
        let first = min(max(0, progress.level.count - 2), PuzzleProgress.levelSize - rows)
        return Array(first..<(first + rows))
    }

    private func state(of i: Int) -> PathTile.State {
        if i < progress.level.count { return progress.level[i] ? .solved : .missed }
        return i == progress.level.count ? .next : .ahead
    }

    /// Tile i's centre: the window's first tile at the bottom, swinging along a sine.
    private func point(_ i: Int, in shown: [Int], size: CGSize) -> CGPoint {
        let row = CGFloat(i - (shown.first ?? 0))
        return CGPoint(x: size.width / 2 + Self.swing * sin(Double(i) * 0.8), y: size.height - Self.tile / 2 - 8 - row * Self.rowHeight)
    }

    private func trail(_ shown: [Int], size: CGSize) -> some View {
        Path { path in
            guard let first = shown.first else { return }
            path.move(to: point(first, in: shown, size: size))
            for i in shown.dropFirst() { path.addLine(to: point(i, in: shown, size: size)) }
        }
        .stroke(Theme.line, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6]))
    }
}

/// One puzzle on the path: a tilted rounded tile with its number or result.
private struct PathTile: View {
    let number: Int
    let state: State

    enum State { case solved, missed, next, ahead }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(fill)
                .frame(width: 30, height: 30)
                .rotationEffect(.degrees(45))
                .shadow(color: state == .next ? Theme.accent.opacity(0.6) : .clear, radius: 10)
            label
        }
        .frame(width: 44, height: 44)
    }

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
