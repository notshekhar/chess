import AppKit
import SwiftUI

/// Where squares sit on a board of a given size, for either orientation.
struct BoardGeometry {
    let size: CGFloat
    let flipped: Bool

    var square: CGFloat { size / 8 }

    func origin(_ index: Int) -> CGPoint {
        let file = CGFloat(index % 8), rank = CGFloat(index / 8)
        return flipped ? CGPoint(x: (7 - file) * square, y: rank * square)
                       : CGPoint(x: file * square, y: (7 - rank) * square)
    }

    func center(_ index: Int) -> CGPoint {
        let o = origin(index)
        return CGPoint(x: o.x + square / 2, y: o.y + square / 2)
    }

    func index(at point: CGPoint) -> Int? {
        guard point.x >= 0, point.y >= 0, point.x < size, point.y < size else { return nil }
        let col = Int(point.x / square), row = Int(point.y / square)
        return flipped ? row * 8 + (7 - col) : (7 - row) * 8 + col
    }
}

struct PieceImage: View {
    @Environment(AppState.self) private var state
    let code: String
    var body: some View {
        // Reading the chosen set ties every piece to it: picking another redraws them all.
        Image(nsImage: PieceImages.image(code, in: state.pieceSet)).resizable().interpolation(.high).antialiased(true)
    }
}
