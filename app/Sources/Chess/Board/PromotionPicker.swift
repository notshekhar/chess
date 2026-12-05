import SwiftUI

/// Queen, rook, bishop and knight in a column from the promotion square
/// toward the board's centre; clicking off it cancels the move.
struct PromotionPicker: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry
    let to: Int

    var body: some View {
        let sq = geometry.square
        let color = to / 8 == 7 ? "w" : "b"
        let o = geometry.origin(to)
        let downward = o.y < geometry.size / 2
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture { state.cancelPromotion() }
            VStack(spacing: 0) {
                ForEach(Array("QRBN".enumerated()), id: \.offset) { _, piece in
                    PieceImage(code: color + String(piece))
                        .frame(width: sq, height: sq)
                        .contentShape(Rectangle())
                        .onTapGesture { state.promote(to: Character(piece.lowercased())) }
                        .pointerCursor()
                }
            }
            .background(RoundedRectangle(cornerRadius: sq * 0.14, style: .continuous).fill(Color(hex: 0xF4F4F4)))
            .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
            .offset(x: o.x, y: downward ? o.y : o.y - sq * 3)
        }
        .frame(width: geometry.size, height: geometry.size, alignment: .topLeading)
    }
}
