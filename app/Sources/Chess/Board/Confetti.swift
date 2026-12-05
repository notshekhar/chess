import SwiftUI

/// Confetti for a game won: pieces burst up from the bottom of the board,
/// tumble, and fall away. Each piece's path comes from its index, so the
/// burst looks the same however often SwiftUI redraws it.
struct Confetti: View {
    let start: Date
    static let length = 3.2

    private static let count = 140
    private static let colours: [Color] = [
        Color(hex: 0x6741FF), Color(hex: 0xB3B5FF), Color(hex: 0x0FCC71), Color(hex: 0xF7C65C),
        Color(hex: 0xFF937F), Color(hex: 0x66E0DF), .white,
    ]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t >= 0, t <= Self.length else { return }
                let fade = min(1, (Self.length - t) / 0.6)
                for i in 0..<Self.count {
                    draw(piece: i, at: t, in: &context, size: size, opacity: fade)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(piece i: Int, at t: Double, in context: inout GraphicsContext, size: CGSize, opacity: Double) {
        let r = { (salt: Int) in Self.unit(i * 7 + salt) }
        // A burst up from the bottom middle, spreading out, pulled back down.
        let vx = (r(1) - 0.5) * 1.3 * size.width
        let vy = -(0.95 + 0.75 * r(2)) * size.height
        let gravity = 1.25 * size.height
        let x = size.width * (0.5 + (r(3) - 0.5) * 0.3) + vx * t * (1 - 0.25 * t / Self.length)
        let y = size.height + vy * t + 0.5 * gravity * t * t
        let width = 5 + 5 * r(4), height = 8 + 7 * r(5)
        let spin = (r(6) - 0.5) * 14 * t
        var piece = context
        piece.translateBy(x: x, y: y)
        piece.rotate(by: .radians(spin))
        // Flipping over as it falls: the paper narrows and widens.
        piece.scaleBy(x: cos(t * (4 + 6 * r(0))), y: 1)
        piece.opacity = opacity
        piece.fill(Path(CGRect(x: -width / 2, y: -height / 2, width: width, height: height)),
                   with: .color(Self.colours[i % Self.colours.count]))
    }

    /// A fixed pseudo-random number in 0..<1 for a seed.
    private static func unit(_ seed: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15
        x ^= x >> 31
        x = x &* 0xBF58476D1CE4E5B9
        x ^= x >> 29
        return Double(x % 10_000) / 10_000
    }
}
