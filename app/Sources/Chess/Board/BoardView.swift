import SwiftUI

/// The board: squares, pieces, arrows and badges stacked, with click, drag
/// and right-drag input. Left button moves pieces; right button draws.
struct BoardView: View {
    @Environment(AppState.self) private var state
    let size: CGFloat
    @State private var drag: BoardDrag?
    @State private var preview: UserArrow?

    /// Pointer travel before a press counts as a drag rather than a click.
    private static let dragThreshold: CGFloat = 4

    var body: some View {
        let geometry = BoardGeometry(size: size, flipped: state.flipped)
        ZStack(alignment: .topLeading) {
            SquaresLayer(geometry: geometry)
            if let celebration = state.celebration { BrilliantWaveLayer(geometry: geometry, celebration: celebration) }
            PiecesLayer(geometry: geometry, drag: drag)
            if let celebration = state.celebration { BrilliantDimLayer(geometry: geometry, celebration: celebration) }
            ArrowsLayer(geometry: geometry, preview: preview)
            if let celebration = state.celebration {
                BoardStamp(celebration: celebration, boardSize: size).frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        // Badges sit on a square's corner and may hang over the board's edge, so they draw outside the clip.
        .overlay(alignment: .topLeading) { BadgesLayer(geometry: geometry) }
        .overlay(alignment: .topLeading) {
            if let promotion = state.promotion { PromotionPicker(geometry: geometry, to: promotion.to) }
        }
        .contentShape(Rectangle())
        .gesture(leftDrag(geometry))
        .overlay(RightDragCatcher(
            onDrag: { a, b in rightDragChanged(geometry, a, b) },
            onEnd: { a, b in rightDragEnded(geometry, a, b) }))
    }

    private func leftDrag(_ geometry: BoardGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard state.promotion == nil else { return }
                if drag == nil { press(geometry, at: value.startLocation) }
                guard var current = drag else { return }
                current.point = value.location
                if hypot(value.translation.width, value.translation.height) > Self.dragThreshold, state.canPick(current.from) {
                    current.moved = true
                }
                drag = current
            }
            .onEnded { value in
                defer { drag = nil }
                guard let ended = drag, let square = geometry.index(at: value.location) else { return }
                if ended.moved {
                    state.drop(from: ended.from, to: square)
                } else if !ended.selectedOnPress {
                    state.tap(square)
                }
            }
    }

    /// A press selects a piece right away (so its moves show while dragging),
    /// unless it lands on a square the selected piece can move to.
    private func press(_ geometry: BoardGeometry, at point: CGPoint) {
        guard let square = geometry.index(at: point) else { return }
        state.clearAnnotations()
        let isTarget = state.selected != nil && state.targets.contains(square)
        let selects = !isTarget && state.canPick(square) && state.selected != square
        if selects { state.selected = square }
        drag = BoardDrag(from: square, point: point, selectedOnPress: selects)
    }

    private func rightDragChanged(_ geometry: BoardGeometry, _ a: CGPoint, _ b: CGPoint) {
        guard let from = geometry.index(at: a) else { return }
        let to = geometry.index(at: b) ?? from
        preview = UserArrow(from: from, to: to)
    }

    private func rightDragEnded(_ geometry: BoardGeometry, _ a: CGPoint, _ b: CGPoint) {
        preview = nil
        guard let from = geometry.index(at: a) else { return }
        state.annotate(from: from, to: geometry.index(at: b) ?? from)
    }
}
