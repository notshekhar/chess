import SwiftUI

/// The right half of Settings: a big board set up in the colours and pieces
/// you're trying, with the last move tinted and coordinates drawn, and
/// buttons to hear the sound set. While a board is being edited it shows
/// the draft, so every colour change lands here as you make it.
struct SettingsPreview: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let theme = state.editingBoard ?? state.theme
        GeometryReader { proxy in
            let size = max(240, floor(min(proxy.size.width, proxy.size.height - captionHeight) / 8) * 8)
            VStack(alignment: .leading, spacing: 14) {
                caption(theme)
                PreviewBoard(theme: theme, pieces: state.pieceSet, size: size)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                SoundPreviewRow()
            }
            .frame(width: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(Theme.snap, value: theme)
    }

    private func caption(_ theme: BoardTheme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("PREVIEW").font(Theme.caps(10)).tracking(0.8).foregroundStyle(Theme.faint)
            Spacer()
            Text(theme.label.isEmpty ? "New board" : theme.label)
                .font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text)
            Text("·").foregroundStyle(Theme.faint)
            Text(state.pieceSet.name).font(Theme.ui(12.5)).foregroundStyle(Theme.dim)
        }
        .lineLimit(1)
    }
}

/// Room for the caption above the board and the sound row below it.
private let captionHeight: CGFloat = 110

/// A board that never moves: an Italian Game after 4…Nf6, drawn from white's
/// side with the last move tinted, so a theme shows every colour it has.
private struct PreviewBoard: View {
    let theme: BoardTheme
    let pieces: PieceSet
    let size: CGFloat

    private static let fen = "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2P2N2/PP1P1PPP/RNBQK2R w KQkq - 1 5"
    private static let men = placement(of: fen)
    /// g8 and f6, as indexes from a1.
    private static let lastMove: Set<Int> = [62, 45]

    var body: some View {
        let square = size / 8
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in drawSquares(&context, square: square) }
            ForEach(Array(Self.men), id: \.key) { index, code in
                Image(nsImage: PieceImages.image(code, in: pieces)).resizable().interpolation(.high)
                    .frame(width: square, height: square)
                    .offset(origin(index, square: square))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    private func origin(_ index: Int, square: CGFloat) -> CGSize {
        CGSize(width: CGFloat(index % 8) * square, height: CGFloat(7 - index / 8) * square)
    }

    private func drawSquares(_ context: inout GraphicsContext, square: CGFloat) {
        let font = Font.system(size: max(9, square * 0.17), weight: .semibold)
        for index in 0..<64 {
            let o = origin(index, square: square)
            let colour = Self.lastMove.contains(index) ? theme.move(index) : theme.square(index)
            context.fill(Path(CGRect(x: o.width, y: o.height, width: square, height: square)), with: .color(colour))
            if index % 8 == 7 {
                context.draw(Text("\(index / 8 + 1)").font(font).foregroundColor(theme.notation(index)),
                             at: CGPoint(x: o.width + square * 0.93, y: o.height + square * 0.05), anchor: .topTrailing)
            }
            if index / 8 == 0 {
                let file = String(Character(UnicodeScalar(UInt8(65 + index))))
                context.draw(Text(file).font(font).foregroundColor(theme.notation(index)),
                             at: CGPoint(x: o.width + square * 0.07, y: o.height + square * 0.96), anchor: .bottomLeading)
            }
        }
    }
}

/// Play buttons for the sounds a set may replace, to hear the set in use.
private struct SoundPreviewRow: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 10)).foregroundStyle(Theme.faint)
                Text(state.soundSet.name).font(Theme.ui(11.5, .medium)).foregroundStyle(Theme.dim)
            }
            FlowRow(spacing: 6) {
                ForEach(Sound.replaceable, id: \.self) { sound in
                    Button { state.previewSounds(sound) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill").font(.system(size: 7.5))
                            Text(sound.title)
                        }
                        .font(Theme.ui(11, .medium))
                        .foregroundStyle(Theme.dim)
                        .padding(.horizontal, 9).frame(height: 24)
                        .background(Capsule().fill(Theme.card))
                    }
                    .buttonStyle(.plain).pointerCursor()
                }
            }
        }
    }
}

/// Lays its children out left to right, wrapping onto new lines.
private struct FlowRow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (subview, point) in zip(subviews, rows.points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return (points, widest, y + line)
    }
}
