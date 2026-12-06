import SwiftUI

/// How each verdict looks, after the site's six icons: !! teal, ! violet, a
/// thumbs-up for solid moves, a thumbs-down for inaccuracies, ? and ?? in
/// reds, and Chess.com's ✕ for a missed chance and brown book for theory.
struct MoveClassStyle {
    let color: Color
    let ink: Color
    let glyph: Glyph
    let label: String

    enum Glyph {
        case text(String)
        case symbol(String)
    }

    /// The site's tally groups best/excellent/good under one thumbs-up.
    static let tallyOrder: [MoveClass] = [.brilliant, .great, .good, .book, .inaccuracy, .mistake, .miss, .blunder]
    /// The grades plain ratings can give.
    static let plainTallyOrder: [MoveClass] = [.good, .inaccuracy, .mistake, .blunder]

    static func of(_ c: MoveClass) -> MoveClassStyle {
        switch c {
        case .brilliant: MoveClassStyle(color: Color(hex: 0x00A9A9), ink: .white, glyph: .text("!!"), label: "Brilliant")
        case .great: MoveClassStyle(color: Color(hex: 0x6741FF), ink: .white, glyph: .text("!"), label: "Great")
        case .best: MoveClassStyle(color: Color(hex: 0xB3B5FF), ink: Color(hex: 0x37009E), glyph: .symbol("star.fill"), label: "Best")
        case .excellent: MoveClassStyle(color: Color(hex: 0xB3B5FF), ink: Color(hex: 0x37009E), glyph: .symbol("hand.thumbsup.fill"), label: "Excellent")
        case .good: MoveClassStyle(color: Color(hex: 0xB3B5FF), ink: Color(hex: 0x37009E), glyph: .symbol("hand.thumbsup.fill"), label: "Good")
        case .book: MoveClassStyle(color: Color(hex: 0xA88865), ink: .white, glyph: .symbol("book.fill"), label: "Book")
        case .forced: MoveClassStyle(color: Color(hex: 0x97AF8B), ink: .white, glyph: .symbol("arrow.right"), label: "Forced")
        case .inaccuracy: MoveClassStyle(color: Color(hex: 0xFF937F), ink: Color(hex: 0x5C1A0C), glyph: .symbol("hand.thumbsdown.fill"), label: "Inaccuracy")
        case .mistake: MoveClassStyle(color: Color(hex: 0xFF765B), ink: .white, glyph: .text("?"), label: "Mistake")
        case .miss: MoveClassStyle(color: Color(hex: 0xEE6B55), ink: .white, glyph: .symbol("xmark"), label: "Miss")
        case .blunder: MoveClassStyle(color: Color(hex: 0xD94424), ink: .white, glyph: .text("??"), label: "Blunder")
        }
    }

    /// The tally bucket a verdict counts in.
    static func bucket(_ c: MoveClass) -> MoveClass {
        switch c {
        case .best, .excellent, .good, .forced: .good
        default: c
        }
    }

    /// Classes that get a marker on the eval graph and a badge on the board's last move.
    static func isNotable(_ c: MoveClass) -> Bool {
        [.brilliant, .great, .inaccuracy, .mistake, .miss, .blunder].contains(c)
    }

    /// The site's move-square tints that replace the theme's: teal for
    /// brilliant, its violet "positive" for great; nil keeps the theme colour.
    static func moveSquare(_ c: MoveClass?, light: Bool) -> Color? {
        switch c {
        case .brilliant: Color(hex: light ? 0x66E0DF : 0x00AFAB)
        case .great: Color(hex: 0xA2A1FF)
        default: nil
        }
    }
}

/// A verdict's rounded-square badge.
struct ClassBadge: View {
    let moveClass: MoveClass
    let size: CGFloat

    var body: some View {
        let style = MoveClassStyle.of(moveClass)
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(style.color)
            .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).stroke(.white.opacity(0.9), lineWidth: max(1, size * 0.06)))
            .overlay {
                switch style.glyph {
                case .text(let s):
                    Text(s).font(.system(size: size * (s.count > 1 ? 0.48 : 0.6), weight: .heavy)).tracking(-size * 0.03)
                        .foregroundStyle(style.ink)
                case .symbol(let name):
                    Image(systemName: name).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(style.ink)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: size * 0.08, y: size * 0.04)
    }
}
