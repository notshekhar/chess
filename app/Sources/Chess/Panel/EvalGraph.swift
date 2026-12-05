import SwiftUI

/// The game's evaluation over time, as the review finds it: White's share
/// filled in violet, notable moves marked with their badges, and a handle at
/// the shown move. Click or drag to jump through the game.
struct EvalGraph: View {
    @Environment(AppState.self) private var state
    static let height: CGFloat = 76
    /// The graph marks only the turning points; inaccuracies would crowd it.
    private static let marked: Set<MoveClass> = [.brilliant, .great, .mistake, .blunder]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let count = max(state.review.nodes.count, 1)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(&context, size: size, count: count) }
                markers(size: size, count: count)
                handle(size: size, count: count)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { seek(x: $0.location.x, width: size.width, count: count) })
        }
        .frame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func point(_ index: Int, _ score: Score, size: CGSize, count: Int) -> CGPoint {
        let inset: CGFloat = 4
        let x = CGFloat(index) / CGFloat(count) * size.width
        let y = inset + (1 - score.whiteShare) * (size.height - inset * 2)
        return CGPoint(x: x, y: y)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, count: Int) {
        var mid = Path()
        mid.move(to: CGPoint(x: 0, y: size.height / 2))
        mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
        context.stroke(mid, with: .color(Theme.faint.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))

        let known = (0...count).compactMap { i in state.review.evals[i].map { point(i, $0, size: size, count: count) } }
        guard known.count > 1 else { return }
        var line = Path()
        line.addLines(known)
        var area = line
        area.addLine(to: CGPoint(x: known.last!.x, y: size.height))
        area.addLine(to: CGPoint(x: known.first!.x, y: size.height))
        area.closeSubpath()
        context.fill(area, with: .linearGradient(Gradient(colors: [Color(hex: 0x8178FF).opacity(0.42), Color(hex: 0x8178FF).opacity(0.08)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(line, with: .color(Color(hex: 0x8178FF)), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
    }

    private func markers(size: CGSize, count: Int) -> some View {
        ForEach(Array(state.review.verdicts.values.filter { Self.marked.contains($0.class) }), id: \.index) { v in
            if let score = state.review.evals[v.index + 1] {
                let p = point(v.index + 1, score, size: size, count: count)
                ClassBadge(moveClass: v.class, size: 15)
                    .position(x: min(max(p.x, 8), size.width - 8), y: min(max(p.y - 10, 8), size.height - 8))
            }
        }
    }

    private func handle(size: CGSize, count: Int) -> some View {
        let index = currentIndex
        let x = CGFloat(index) / CGFloat(count) * size.width
        return RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0xd6d6d6).opacity(0.75))
            .frame(width: 4, height: size.height - 8)
            .position(x: min(max(x, 3), size.width - 3), y: size.height / 2)
    }

    /// The shown node's place on the mainline (0 = start); off the mainline, where it branched.
    private var currentIndex: Int {
        for id in state.tree.path(to: state.current).reversed() {
            if let i = state.review.nodes.firstIndex(of: id) { return i + 1 }
        }
        return 0
    }

    private func seek(x: CGFloat, width: CGFloat, count: Int) {
        let index = Int((x / max(width, 1) * CGFloat(count)).rounded())
        let clamped = min(max(index, 0), state.review.nodes.count)
        let target = clamped == 0 ? GameTree.root : state.review.nodes[clamped - 1]
        if target != state.current { state.go(to: target) }
    }
}
