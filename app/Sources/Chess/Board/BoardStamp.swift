import SwiftUI

/// A word stamped onto the middle of the board as a celebration's wave
/// starts: CHECKMATE drops in from large in gold with a bump; DRAW settles in
/// grey, smaller, with a little wobble. Both fade with the celebration.
struct BoardStamp: View {
    let celebration: BrilliantCelebration
    let boardSize: CGFloat

    /// How long the drop takes.
    private static let drop = 0.32

    var body: some View {
        if let look = Look(celebration.wash) {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(celebration.start)
                let p = (t - BrilliantCelebration.touchdown) / Self.drop
                if p >= 0 {
                    let landed = min(p, 1)
                    Text(look.word)
                        .font(.system(size: boardSize * look.size, weight: .heavy)).italic()
                        .tracking(boardSize * 0.004)
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, boardSize * 0.05).padding(.vertical, boardSize * 0.022)
                        .background(Capsule().fill(look.colour))
                        .overlay(Capsule().stroke(.white.opacity(0.92), lineWidth: max(2, boardSize * 0.008)))
                        .shadow(color: .black.opacity(0.35), radius: boardSize * 0.03, y: boardSize * 0.012)
                        .rotationEffect(.degrees(look.tilt + look.wobble(t - BrilliantCelebration.touchdown)))
                        .scaleEffect(1 + look.fall * (1 - Self.easeOutBack(landed)))
                        .opacity(min(landed * 2.5, 1) * celebration.intensity(at: t))
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// How each kind of ending is stamped.
    private struct Look {
        let word: String
        let colour: Color
        let size: CGFloat
        let tilt: Double
        /// How much bigger than its resting size it starts its drop.
        let fall: Double
        /// Degrees of wobble after landing, dying away.
        let wobbleDegrees: Double

        init?(_ wash: BrilliantCelebration.Wash) {
            switch wash {
            case .checkmate: (word, colour, size, tilt, fall, wobbleDegrees) = ("CHECKMATE", Color(hex: 0xE0A22E), 0.075, -6, 0.9, 0)
            case .draw: (word, colour, size, tilt, fall, wobbleDegrees) = ("DRAW", Color(hex: 0x6E6A7C), 0.06, 4, 0.35, 5)
            case .brilliant, .solved, .great: return nil
            }
        }

        func wobble(_ t: Double) -> Double {
            guard wobbleDegrees > 0, t > 0 else { return 0 }
            return wobbleDegrees * sin(t * 14) * exp(-t * 3.5)
        }
    }

    /// Ease out with an overshoot past 1, so the stamp lands with a bump.
    private static func easeOutBack(_ x: Double) -> Double {
        let c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }
}
