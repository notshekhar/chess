import SwiftUI

/// A word stamped onto the middle of the board as a celebration's wave
/// starts: CHECKMATE drops in from large in gold with a bump; DRAW settles in
/// half white, half black (both players), with a little wobble; RESIGNS and
/// TIME land in the colour of the side that lost. All fade with the celebration.
struct BoardStamp: View {
    let celebration: BrilliantCelebration
    let boardSize: CGFloat

    /// How long the drop takes.
    private static let drop = 0.32

    var body: some View {
        if let look = Look(celebration) {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(celebration.start)
                let p = (t - BrilliantCelebration.touchdown) / Self.drop
                if p >= 0 {
                    let landed = min(p, 1)
                    Text(look.word)
                        .font(.system(size: boardSize * look.size, weight: .heavy)).italic()
                        .tracking(boardSize * 0.004)
                        .foregroundStyle(Self.halves(look.ink))
                        .fixedSize()
                        .padding(.horizontal, boardSize * 0.05).padding(.vertical, boardSize * 0.022)
                        .background(Capsule().fill(Self.halves(look.fill)))
                        .overlay(Capsule().stroke(look.edge, lineWidth: max(2, boardSize * 0.008)))
                        .shadow(color: .black.opacity(0.35), radius: boardSize * 0.03, y: boardSize * 0.012)
                        .rotationEffect(.degrees(look.tilt + look.wobble(t - BrilliantCelebration.touchdown)))
                        .scaleEffect(1 + look.fall * (1 - Self.easeOutBack(landed)))
                        .opacity(min(landed * 2.5, 1) * celebration.intensity(at: t))
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// One colour, or two split down the middle (a draw: White's side, Black's side).
    private static func halves(_ colours: [Color]) -> LinearGradient {
        let left = colours.first ?? .white, right = colours.last ?? left
        return LinearGradient(stops: [.init(color: left, location: 0), .init(color: left, location: 0.5),
                                      .init(color: right, location: 0.5), .init(color: right, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
    }

    /// How each kind of ending is stamped.
    private struct Look {
        let word: String
        /// The capsule and the letters: one colour each, or a left and right half.
        let fill: [Color]
        let ink: [Color]
        let edge: Color
        let size: CGFloat
        let tilt: Double
        /// How much bigger than its resting size it starts its drop.
        let fall: Double
        /// Degrees of wobble after landing, dying away.
        let wobbleDegrees: Double

        // The pieces' own colours, so a side's stamp looks like its pieces.
        private static let whiteSide = Color(hex: 0xF4F4F4), blackSide = Color(hex: 0x3D354F)
        private static let whiteInk = Color(hex: 0x2B2533)

        init?(_ celebration: BrilliantCelebration) {
            let white = celebration.loserIsWhite ?? true
            let side = white ? [Self.whiteSide] : [Self.blackSide], sideInk = white ? [Self.whiteInk] : [Color.white]
            let sideEdge = white ? Color(hex: 0x524667) : Color.white.opacity(0.92)
            switch celebration.wash {
            case .checkmate:
                (word, fill, ink, edge) = ("CHECKMATE", [Color(hex: 0xE0A22E)], [.white], .white.opacity(0.92))
                (size, tilt, fall, wobbleDegrees) = (0.075, -6, 0.9, 0)
            case .draw:
                (word, fill, ink, edge) = ("DRAW", [Self.whiteSide, Self.blackSide], [Self.whiteInk, .white], .white.opacity(0.92))
                (size, tilt, fall, wobbleDegrees) = (0.06, 4, 0.35, 5)
            case .resigned:
                (word, fill, ink, edge) = ("RESIGNS", side, sideInk, sideEdge)
                (size, tilt, fall, wobbleDegrees) = (0.065, -4, 0.6, 3)
            case .flagged:
                (word, fill, ink, edge) = ("TIME", side, sideInk, sideEdge)
                (size, tilt, fall, wobbleDegrees) = (0.065, 4, 0.6, 3)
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
