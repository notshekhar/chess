import SwiftUI

/// The squares, their coordinates, and everything tinted onto them: the last
/// move, the selection, check, right-click marks and legal-move dots.
struct SquaresLayer: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in drawSquares(&context) }
            lastMove
            premove
            selection
            check
            marks
            Canvas { context, _ in drawCoordinates(&context) }
            dots
        }
        .frame(width: geometry.size, height: geometry.size)
        .allowsHitTesting(false)
    }

    private func drawSquares(_ context: inout GraphicsContext) {
        let sq = geometry.square
        for index in 0..<64 {
            let o = geometry.origin(index)
            context.fill(Path(CGRect(origin: o, size: CGSize(width: sq, height: sq))), with: .color(state.theme.square(index)))
        }
    }

    /// Ranks in the top-right of the right-hand file, files in the bottom-left of the bottom rank.
    private func drawCoordinates(_ context: inout GraphicsContext) {
        let theme = state.theme
        let sq = geometry.square
        let font = Font.system(size: max(9, sq * 0.17), weight: .semibold)
        for row in 0..<8 {
            let index = geometry.index(at: CGPoint(x: geometry.size - 1, y: CGFloat(row) * sq + 1))!
            let text = Text("\(index / 8 + 1)").font(font).foregroundColor(theme.notation(index))
            let o = geometry.origin(index)
            context.draw(text, at: CGPoint(x: o.x + sq - sq * 0.07, y: o.y + sq * 0.05), anchor: .topTrailing)
        }
        for col in 0..<8 {
            let index = geometry.index(at: CGPoint(x: CGFloat(col) * sq + 1, y: geometry.size - 1))!
            let file = Character(UnicodeScalar(UInt8(65 + index % 8)))
            let text = Text(String(file)).font(font).foregroundColor(theme.notation(index))
            let o = geometry.origin(index)
            context.draw(text, at: CGPoint(x: o.x + sq * 0.07, y: o.y + sq - sq * 0.04), anchor: .bottomLeading)
        }
    }

    /// Every queued premove's squares, in the sites' warning red.
    @ViewBuilder private var premove: some View {
        if state.current == state.match?.tip {
            let squares = Set(state.premoves.flatMap { [$0.from, $0.to] })
            ForEach(Array(squares), id: \.self) { index in
                tint(index, Color(hex: 0xF42A32).opacity(state.theme.isLight(index) ? 0.55 : 0.6))
            }
        }
    }

    @ViewBuilder private var lastMove: some View {
        if let ply = state.lastMove {
            let verdict = state.verdict(for: state.current)?.class
            ForEach([ply.from, ply.to], id: \.self) { index in
                tint(index, MoveClassStyle.moveSquare(verdict, light: state.theme.isLight(index)) ?? state.theme.move(index))
            }
            .id(state.current)
        }
    }

    @ViewBuilder private var selection: some View {
        if let selected = state.selected {
            tint(selected, state.theme.move(selected).opacity(0.8))
        }
    }

    @ViewBuilder private var check: some View {
        if let position = state.position, position.check,
           let king = placement(of: state.fen).first(where: { $0.value == (position.whiteToMove ? "wK" : "bK") })?.key {
            let o = geometry.origin(king)
            RadialGradient(colors: [BoardInk.checkCenter, BoardInk.checkEdge], center: .center,
                           startRadius: 0, endRadius: geometry.square * 0.72)
                .frame(width: geometry.square, height: geometry.square)
                .offset(x: o.x, y: o.y)
        }
    }

    private var marks: some View {
        ForEach(Array(state.userMarks), id: \.self) { index in
            tint(index, BoardInk.userMark)
        }
    }

    private var dots: some View {
        let occupied = placement(of: state.fen)
        return ForEach(state.targets, id: \.self) { index in
            let o = geometry.origin(index)
            let sq = geometry.square
            Group {
                if occupied[index] != nil {
                    Circle().strokeBorder(BoardInk.legalDot, lineWidth: sq * 0.08).padding(sq * 0.04)
                } else {
                    Circle().fill(BoardInk.legalDot).padding(sq * 0.36)
                }
            }
            .frame(width: sq, height: sq)
            .offset(x: o.x, y: o.y)
        }
    }

    private func tint(_ index: Int, _ color: Color) -> some View {
        let o = geometry.origin(index)
        return Rectangle().fill(color)
            .frame(width: geometry.square, height: geometry.square)
            .offset(x: o.x, y: o.y)
    }
}
