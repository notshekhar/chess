import SwiftUI

/// Board colours: taketaketake.com's themes, already darkened the way the
/// site does for dark mode (their OKLCH lightness shift, computed once).
struct BoardTheme: Identifiable, Equatable {
    let id: String
    let label: String
    let light: Color
    let dark: Color
    let moveOnLight: Color
    let moveOnDark: Color

    func square(_ index: Int) -> Color { isLight(index) ? light : dark }
    func move(_ index: Int) -> Color { isLight(index) ? moveOnLight : moveOnDark }
    /// Coordinates are drawn in the opposite square colour.
    func notation(_ index: Int) -> Color { isLight(index) ? dark : light }

    func isLight(_ index: Int) -> Bool { (index / 8 + index % 8) % 2 == 1 }

    static let royal = BoardTheme(id: "royal", label: "Royal", light: Color(hex: 0xADAFE0), dark: Color(hex: 0x5C44D9),
                                  moveOnLight: Color(hex: 0xE797ED), moveOnDark: Color(hex: 0xE980F1))
    static let original = BoardTheme(id: "original", label: "Original", light: Color(hex: 0xB0A5CB), dark: Color(hex: 0x8472AC),
                                     moveOnLight: Color(hex: 0xBBB1FF), moveOnDark: Color(hex: 0x9F90FF))
    static let coffeehouse = BoardTheme(id: "coffeehouse", label: "Coffeehouse", light: Color(hex: 0xC9AF8A), dark: Color(hex: 0x9E6C47),
                                        moveOnLight: Color(hex: 0x5F8F3C), moveOnDark: Color(hex: 0x507B2E))
    static let noir = BoardTheme(id: "noir", label: "Noir", light: Color(hex: 0xC9C9C9), dark: Color(hex: 0x555555),
                                 moveOnLight: Color(hex: 0xB6ADF1), moveOnDark: Color(hex: 0xA79AF1))

    static let all = [royal, original, coffeehouse, noir]
    static func named(_ id: String?) -> BoardTheme { all.first { $0.id == id } ?? royal }
}

/// Colours the site uses on top of any theme.
enum BoardInk {
    static let checkCenter = Color(hex: 0xF1B8AD)
    static let checkEdge = Color(hex: 0xF35342)
    // The site draws every arrow at 80% opacity.
    static let engineArrow = Color.white.opacity(0.8)
    static let threatArrow = Color(hex: 0x7D65A9).opacity(0.8)
    static let userArrow = Color(hex: 0xF5B83D).opacity(0.85)
    static let userMark = Color(hex: 0xFF4D31).opacity(0.75)
    static let legalDot = Color.black.opacity(0.2)
}
