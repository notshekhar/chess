import SwiftUI

/// taketaketake.com's brilliant-move celebration, around the slam: the board
/// dims except the squares the piece crosses, and when it lands a teal wave
/// runs out from the landing square over the squares of its colour, lifting
/// the dim as it passes, while a "BRILLIANT" label slides out of the badge.
/// Every number is the site's own, from its board shaders and timeline.
struct BrilliantCelebration: Equatable {
    let from: Int
    let to: Int
    let start: Date
    /// The wave's colour: brilliant's teal, green for a solved puzzle, gold
    /// for a checkmate, grey for a draw; a resignation or a flag takes the
    /// losing side's colour (`loserIsWhite`).
    var wash = Wash.brilliant
    /// The side that resigned or ran out of time, for those endings.
    var loserIsWhite: Bool?

    /// The wave's tint on a light or dark square: an ending one side lost
    /// washes the board in that side's colour, so you see who it was.
    func tint(onLight: Bool) -> Color {
        guard let white = loserIsWhite else { return onLight ? wash.light : wash.dark }
        switch (white, onLight) {
        case (true, true): return Color(hex: 0xF4F4F4)
        case (true, false): return Color(hex: 0xC9C6D6)
        case (false, true): return Color(hex: 0x6F6782)
        case (false, false): return Color(hex: 0x3D354F)
        }
    }

    enum Wash {
        case brilliant, solved, checkmate, draw, resigned, flagged, great

        /// A great move lights the squares around it, leaving the rest of the board as it is.
        var dims: Bool { self != .great }
        /// How far (in squares) a great move's wave carries; the others cross the whole board.
        var reach: Double? { self == .great ? 2.4 : nil }

        /// The tint on light squares and on dark ones.
        var light: Color {
            switch self {
            case .brilliant: BrilliantCelebration.lightTint
            case .solved: Color(hex: 0x4DDB93)
            case .checkmate: Color(hex: 0xF7C65C)
            // A resignation or flag without a side (never made) washes like a draw.
            case .draw, .resigned, .flagged: Color(hex: 0xC9C6D6)
            case .great: Color(hex: 0xA2A1FF)
            }
        }

        var dark: Color {
            switch self {
            case .brilliant: BrilliantCelebration.darkTint
            case .solved: Color(hex: 0x14B866)
            case .checkmate: Color(hex: 0xE0A22E)
            case .draw, .resigned, .flagged: Color(hex: 0x8D89A0)
            case .great: Color(hex: 0x8A7DFF)
            }
        }
    }

    // The site's timeline, in seconds from the start of the move.
    static let fadeIn = 0.24
    static let touchdown = HeroMove.slamLanding
    static let labelStart = touchdown + 0.2
    static let labelIntro = 0.3
    static let labelHold = 1.6
    static let labelExit = 0.3
    static let fadeOutStart = labelStart + labelIntro + labelHold + labelExit
    static let fadeOut = 0.3
    static let length = fadeOutStart + fadeOut

    // The wave: 75 ms per square of distance, a 120 ms ease-out rise, then a 400 ms fall.
    private static let msPerSquare = 75.0
    private static let attackMs = 120.0
    private static let decayMs = 400.0
    private static let decayExponent = 2.5
    /// The wave is drawn until 2.5 s after the move starts (at least 200 ms after landing).
    private static let glowEndMs = max(2500 - touchdown * 1000, 200)
    private static let dimMax = 0.5
    private static let tintAlpha = 0.95
    static let lightTint = Color(hex: 0x33BABA)
    static let darkTint = Color(hex: 0x00A9A9)

    /// Squares the piece crosses stay lit: a line for sliders, an L for a knight.
    var corridor: Set<Int> {
        let df = to % 8 - from % 8, dr = to / 8 - from / 8
        let square = { (file: Int, rank: Int) in rank * 8 + file }
        var file = from % 8, rank = from / 8
        if df == 0 || dr == 0 || abs(df) == abs(dr) {
            let steps = max(abs(df), abs(dr))
            return Set((0...steps).map { square(file + df.signum() * $0, rank + dr.signum() * $0) })
        }
        guard (abs(df), abs(dr)) == (1, 2) || (abs(df), abs(dr)) == (2, 1) else { return [from, to] }
        var path = [from]
        if abs(df) > abs(dr) {
            for _ in 0..<abs(df) { file += df.signum(); path.append(square(file, rank)) }
            path.append(square(file, rank + dr))
        } else {
            for _ in 0..<abs(dr) { rank += dr.signum(); path.append(square(file, rank)) }
            path.append(square(file + df, rank))
        }
        return Set(path)
    }

    /// How strongly the whole effect shows: on, then eased away at the end.
    func intensity(at t: TimeInterval) -> Double {
        guard t > Self.fadeOutStart else { return 1 }
        return 1 - easeInOutCubic(min((t - Self.fadeOutStart) / Self.fadeOut, 1))
    }

    /// Milliseconds since the wave reached a square (negative before it does).
    private func waveTime(_ square: Int, at t: TimeInterval) -> Double {
        let df = Double(square % 8 - to % 8), dr = Double(square / 8 - to / 8)
        return (t - Self.touchdown) * 1000 - (df * df + dr * dr).squareRoot() * Self.msPerSquare
    }

    /// The black veil over a square: fades in with the move, lifts as the wave arrives.
    func dim(_ square: Int, at t: TimeInterval, corridor: Set<Int>) -> Double {
        guard wash.dims, !corridor.contains(square) else { return 0 }
        let dimIn = easeInOutCubic(min(max(t / Self.fadeIn, 0), 1))
        let lit = easeOutCubic(min(max(waveTime(square, at: t) / Self.attackMs, 0), 1))
        return dimIn * (1 - lit) * Self.dimMax * intensity(at: t)
    }

    /// The tint on a square as the wave passes: only squares of the landing
    /// square's colour light, except a great move's short wave, which lights
    /// every square it reaches.
    func wave(_ square: Int, at t: TimeInterval) -> Double {
        let df = Double(square % 8 - to % 8), dr = Double(square / 8 - to / 8)
        if let reach = wash.reach, (df * df + dr * dr).squareRoot() > reach { return 0 }
        let sameColour = wash.reach != nil || (square % 8 + square / 8) % 2 == (to % 8 + to / 8) % 2
        guard sameColour, square != to, square != from, (t - Self.touchdown) * 1000 < Self.glowEndMs else { return 0 }
        let u = waveTime(square, at: t)
        let attack = easeOutCubic(min(max(u / Self.attackMs, 0), 1))
        let decay = min(max((u - Self.attackMs) / Self.decayMs, 0), 1)
        return attack * pow(1 - decay, Self.decayExponent) * Self.tintAlpha * intensity(at: t)
    }

    /// The label's opacity and slide (in points, toward the badge) at time t, or nil when hidden.
    func label(at t: TimeInterval) -> (opacity: Double, slide: CGFloat)? {
        let total = Self.labelIntro + Self.labelHold + Self.labelExit
        let p = (t - Self.labelStart) / total
        guard p >= 0, p <= 1 else { return nil }
        let intro = Self.labelIntro / total, hold = (Self.labelIntro + Self.labelHold) / total
        switch p {
        case ..<intro:
            let e = 1 - pow(1 - p / intro, 2)
            return (e, CGFloat(-14 * (1 - e)))
        case ..<hold:
            return (1, 0)
        default:
            let e = pow((p - hold) / (1 - hold), 2)
            return (1 - e, CGFloat(-10 * e))
        }
    }
}

func easeOutCubic(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
func easeInOutCubic(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }

/// The teal wave, drawn on the squares beneath the pieces.
struct BrilliantWaveLayer: View {
    @Environment(AppState.self) private var state
    let geometry: BoardGeometry
    let celebration: BrilliantCelebration

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let t = timeline.date.timeIntervalSince(celebration.start)
                for square in 0..<64 {
                    let alpha = celebration.wave(square, at: t)
                    guard alpha > 0.001 else { continue }
                    let tint = celebration.tint(onLight: state.theme.isLight(square))
                    context.fill(Path(rect(square)), with: .color(tint.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func rect(_ square: Int) -> CGRect {
        CGRect(origin: geometry.origin(square), size: CGSize(width: geometry.square, height: geometry.square))
    }
}

/// The dim over squares and pieces alike, leaving the piece's path in the light.
struct BrilliantDimLayer: View {
    let geometry: BoardGeometry
    let celebration: BrilliantCelebration

    var body: some View {
        let corridor = celebration.corridor
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let t = timeline.date.timeIntervalSince(celebration.start)
                for square in 0..<64 {
                    let alpha = celebration.dim(square, at: t, corridor: corridor)
                    guard alpha > 0.001 else { continue }
                    let rect = CGRect(origin: geometry.origin(square), size: CGSize(width: geometry.square, height: geometry.square))
                    context.fill(Path(rect), with: .color(.black.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The "BRILLIANT" pill sliding out of the badge toward the board's middle.
struct BrilliantLabel: View {
    let celebration: BrilliantCelebration
    let badgeSize: CGFloat
    /// +1 when the badge is on the left half, so the pill runs right; -1 otherwise.
    let direction: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            if let label = celebration.label(at: timeline.date.timeIntervalSince(celebration.start)) {
                let height = badgeSize * 0.8
                Text("BRILLIANT")
                    .font(.system(size: height * 0.5, weight: .heavy)).italic()
                    .tracking(height * 0.02)
                    .foregroundStyle(.white)
                    .fixedSize()
                    .padding(.leading, direction > 0 ? badgeSize * 0.64 : height * 0.45)
                    .padding(.trailing, direction > 0 ? height * 0.45 : badgeSize * 0.64)
                    .frame(height: height)
                    .background(Capsule().fill(BrilliantCelebration.darkTint))
                    .overlay(Capsule().stroke(.white.opacity(0.9), lineWidth: max(1, badgeSize * 0.05)))
                    .shadow(color: .black.opacity(0.25), radius: badgeSize * 0.08, y: badgeSize * 0.04)
                    .opacity(label.opacity)
                    .offset(x: direction * label.slide)
            }
        }
        .allowsHitTesting(false)
    }
}
