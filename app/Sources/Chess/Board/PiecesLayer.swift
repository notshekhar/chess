import SwiftUI

/// The pieces. Each keeps its identity across moves, so changing position
/// slides it (the animation comes from AppState.go); the piece being dragged
/// follows the pointer instead.
struct PiecesLayer: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry
    let drag: BoardDrag?

    var body: some View {
        let sq = geometry.square
        ZStack(alignment: .topLeading) {
            ForEach(state.tracker.pieces) { piece in
                let lifted = drag?.from == piece.square && drag?.moved == true
                if let hero = state.hero, hero.pieceID == piece.id {
                    FlyingPiece(code: piece.code, hero: hero, geometry: geometry).zIndex(1)
                } else {
                    PieceImage(code: piece.code)
                        .frame(width: sq, height: sq)
                        .position(geometry.center(piece.square))
                        .opacity(lifted ? 0.35 : 1)
                        .transition(.opacity)
                }
            }
            // From the drawn pieces, so a premoved piece can be dragged on again.
            if let drag, drag.moved, let code = state.tracker.pieces.first(where: { $0.square == drag.from })?.code {
                PieceImage(code: code)
                    .frame(width: sq * 1.08, height: sq * 1.08)
                    .shadow(color: .black.opacity(0.35), radius: sq * 0.08, y: sq * 0.06)
                    .position(drag.point)
                    .transaction { $0.animation = nil }
            }
        }
        .frame(width: geometry.size, height: geometry.size, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// A celebrated move's piece, posed frame by frame along its flight.
private struct FlyingPiece: View {
    let code: String
    let hero: HeroMove
    let geometry: BoardGeometry

    var body: some View {
        TimelineView(.animation) { timeline in
            let pose = hero.pose(at: timeline.date.timeIntervalSince(hero.start))
            let a = geometry.center(hero.from), b = geometry.center(hero.to)
            let sq = geometry.square
            PieceImage(code: code)
                .frame(width: sq, height: sq)
                .scaleEffect(pose.scale)
                .shadow(color: .black.opacity(0.3 * Double(min(pose.lift, 1))), radius: sq * 0.12 * pose.lift, y: sq * 0.2 * pose.lift)
                .position(x: a.x + (b.x - a.x) * pose.travel,
                          y: a.y + (b.y - a.y) * pose.travel - pose.lift * sq)
        }
    }
}

/// A left-button drag in progress on the board.
struct BoardDrag: Equatable {
    let from: Int
    var point: CGPoint
    var moved = false
    /// The press selected this piece, so letting go without moving keeps it selected.
    let selectedOnPress: Bool
}
