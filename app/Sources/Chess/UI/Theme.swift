import SwiftUI

/// Chess's look, after taketaketake.com's dark mode with Ping's controls: a
/// near-black page, a slightly lifted sidebar, charcoal cards, rounded type,
/// one violet for "on", and the move-quality colours. Only pieces move;
/// everything else just appears.
enum Theme {
    static let page = Color(hex: 0x111111)
    static let sidebar = Color(hex: 0x171717)
    static let bar = Color(hex: 0x111111)
    static let card = Color(hex: 0x1f1f1f)
    static let raised = Color(hex: 0x2a2a2a)
    static let well = Color(hex: 0x181818)
    static let hairline = Color(hex: 0x262626)
    static let line = Color(hex: 0x353535)
    static let text = Color(hex: 0xf4f4f4)
    static let dim = Color(hex: 0x9a9a9a)
    static let faint = Color(hex: 0x5c5c5c)
    static let accent = Color(hex: 0x6741ff)
    static let accentSoft = Color(hex: 0xb3b5ff)
    static let fail = Color(hex: 0xed5030)
    static let good = Color(hex: 0x0fcc71)
    static let chip = Color(hex: 0xe4e4e4)
    static let chipText = Color(hex: 0x191919)

    /// UI appear/leave: fast ease-out, ~0.2 s.
    static let snap = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.22)

    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func caps(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: opacity)
    }
}
