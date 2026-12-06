import SwiftUI

/// Arrows over the pieces, as taketaketake.com draws them: the engine's best
/// move in translucent white with a lightning badge (and, when switched on,
/// the other lines' moves fainter, each badged with its rank), the idea of the move
/// just played (what it now attacks) in the site's threat purple, and arrows
/// right-dragged while thinking. Knight arrows bend into an L.
struct ArrowsLayer: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry
    let preview: UserArrow?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let threat = state.position?.threat, state.lastMove != nil {
                arrow(Square.index(threat.from), Square.index(threat.to), BoardInk.threatArrow)
            }
            // Every arrow, then every badge, each ranked so the best move's
            // arrow and lightning always lie on top of the other lines'.
            ForEach(state.engineArrows, id: \.self) { line in
                arrow(line.from, line.to, BoardInk.engineArrow(rank: line.rank)).zIndex(Self.layer(line))
            }
            ForEach(state.engineArrows, id: \.self) { line in
                badge(line).zIndex(Self.layer(line) + 10)
            }
            ForEach(state.userArrows, id: \.self) { a in arrow(a.from, a.to, BoardInk.userArrow) }
            if let preview, preview.from != preview.to { arrow(preview.from, preview.to, BoardInk.userArrow.opacity(0.6)) }
        }
        .frame(width: geometry.size, height: geometry.size, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// Higher for better lines: rank 1 above 2 above 3.
    private static func layer(_ line: EngineArrow) -> Double { Double(10 - line.rank) }

    private func arrow(_ from: Int, _ to: Int, _ color: Color) -> some View {
        ArrowShape(points: route(from, to), square: geometry.square).fill(color)
    }

    /// Centre to centre; a knight's goes along its long leg, then turns.
    private func route(_ from: Int, _ to: Int) -> [CGPoint] {
        let a = geometry.center(from), b = geometry.center(to)
        let df = abs(to % 8 - from % 8), dr = abs(to / 8 - from / 8)
        guard (df == 1 && dr == 2) || (df == 2 && dr == 1) else { return [a, b] }
        let corner = abs(b.x - a.x) > abs(b.y - a.y) ? CGPoint(x: b.x, y: a.y) : CGPoint(x: a.x, y: b.y)
        return [a, corner, b]
    }

    /// On a knight arrow's corner, else halfway along: the best move's
    /// lightning in white, the others' rank in dark.
    private func badge(_ line: EngineArrow) -> some View {
        let points = route(line.from, line.to)
        let spot = points.count == 3 ? points[1] : CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
        let size = geometry.square * (line.rank == 1 ? 0.36 : 0.3)
        let best = line.rank == 1
        return Circle().fill(best ? Color.white : Color(hex: 0x222222))
            .overlay {
                if best {
                    Image(systemName: "bolt.fill").font(.system(size: size * 0.52, weight: .bold)).foregroundStyle(Color(hex: 0x222222))
                } else {
                    Text(String(line.rank)).font(.system(size: size * 0.6, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                }
            }
            .overlay { if !best { Circle().stroke(.white.opacity(0.7), lineWidth: max(1, size * 0.06)) } }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            .position(spot)
    }
}

/// An arrow along a route of square centres, in board units so it scales:
/// a squared-off shaft (mitred at a knight's corner) and a wide head. One
/// filled path, so a translucent arrow never darkens where its parts meet.
struct ArrowShape: Shape {
    let points: [CGPoint]
    let square: CGFloat

    func path(in rect: CGRect) -> Path {
        guard points.count >= 2, let last = points.last else { return Path() }
        let prev = points[points.count - 2]
        let dx = last.x - prev.x, dy = last.y - prev.y
        let length = hypot(dx, dy)
        guard length > 0 else { return Path() }
        let ux = dx / length, uy = dy / length
        let shaft = square * 0.19, headWidth = square * 0.46, headLength = square * 0.38
        let tip = CGPoint(x: last.x - ux * square * 0.08, y: last.y - uy * square * 0.08)
        let neck = CGPoint(x: tip.x - ux * headLength, y: tip.y - uy * headLength)

        // The shaft starts a little off the moving piece's centre and stops at the head.
        var line = Path()
        let first = points[0], second = points[1]
        let fl = hypot(second.x - first.x, second.y - first.y)
        line.move(to: CGPoint(x: first.x + (second.x - first.x) / fl * square * 0.12, y: first.y + (second.y - first.y) / fl * square * 0.12))
        for p in points.dropFirst().dropLast() { line.addLine(to: p) }
        line.addLine(to: neck)
        var out = line.strokedPath(StrokeStyle(lineWidth: shaft, lineCap: .butt, lineJoin: .miter))

        let px = -uy, py = ux
        var head = Path()
        head.move(to: CGPoint(x: neck.x + px * headWidth / 2, y: neck.y + py * headWidth / 2))
        head.addLine(to: tip)
        head.addLine(to: CGPoint(x: neck.x - px * headWidth / 2, y: neck.y - py * headWidth / 2))
        head.closeSubpath()
        out.addPath(head)
        return out
    }
}
