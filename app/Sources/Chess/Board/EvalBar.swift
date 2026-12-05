import SwiftUI

/// The thin bar beside the board: White's share fills from White's side,
/// with the score in a small chip riding the boundary.
struct EvalBar: View {
    @Environment(AppState.self) private var state
    let height: CGFloat
    static let width: CGFloat = 12

    var body: some View {
        let score = state.barScore
        let white = score.whiteShare
        let whiteHeight = height * min(0.98, max(0.02, white))
        ZStack(alignment: state.flipped ? .top : .bottom) {
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x4b4b4b))
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xd6d6d6)).frame(height: whiteHeight)
        }
        .frame(width: Self.width, height: height)
        .overlay(alignment: state.flipped ? .top : .bottom) {
            Text(score.label)
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.chipText)
                .padding(.horizontal, 4).frame(height: 15)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xf4f4f4)))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0x4b4b4b), lineWidth: 0.5))
                .fixedSize()
                .offset(y: state.flipped ? whiteHeight - 7.5 : -(whiteHeight - 7.5))
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: white)
        .help("Evaluation: \(score.label)")
    }
}
