import SwiftUI

/// Board colours: taketaketake.com's themes, already darkened the way the
/// site does for dark mode (their OKLCH lightness shift, computed once).
struct BoardTheme: Identifiable, Equatable, Codable {
    let id: String
    let label: String
    /// Colours as 0xRRGGBB, so a theme of your own saves as plain JSON.
    let lightHex: UInt32
    let darkHex: UInt32
    let moveOnLightHex: UInt32
    let moveOnDarkHex: UInt32

    var light: Color { Color(hex: lightHex) }
    var dark: Color { Color(hex: darkHex) }
    var moveOnLight: Color { Color(hex: moveOnLightHex) }
    var moveOnDark: Color { Color(hex: moveOnDarkHex) }

    /// Themes you made carry this prefix; the built-in ones can't be deleted.
    static let customPrefix = "custom-"
    var isCustom: Bool { id.hasPrefix(Self.customPrefix) }

    func square(_ index: Int) -> Color { isLight(index) ? light : dark }
    func move(_ index: Int) -> Color { isLight(index) ? moveOnLight : moveOnDark }
    /// Coordinates are drawn in the opposite square colour.
    func notation(_ index: Int) -> Color { isLight(index) ? dark : light }

    func isLight(_ index: Int) -> Bool { (index / 8 + index % 8) % 2 == 1 }

    static let royal = BoardTheme(id: "royal", label: "Royal", lightHex: 0xADAFE0, darkHex: 0x5C44D9,
                                  moveOnLightHex: 0xE797ED, moveOnDarkHex: 0xE980F1)
    static let original = BoardTheme(id: "original", label: "Original", lightHex: 0xB0A5CB, darkHex: 0x8472AC,
                                     moveOnLightHex: 0xBBB1FF, moveOnDarkHex: 0x9F90FF)
    static let coffeehouse = BoardTheme(id: "coffeehouse", label: "Coffeehouse", lightHex: 0xC9AF8A, darkHex: 0x9E6C47,
                                        moveOnLightHex: 0x5F8F3C, moveOnDarkHex: 0x507B2E)
    static let noir = BoardTheme(id: "noir", label: "Noir", lightHex: 0xC9C9C9, darkHex: 0x555555,
                                 moveOnLightHex: 0xB6ADF1, moveOnDarkHex: 0xA79AF1)

    /// The themes that ship; yours are added after them (AppState.boardThemes).
    static let builtIn = [royal, original, coffeehouse, noir]
}

/// Colours the site uses on top of any theme.
enum BoardInk {
    static let checkCenter = Color(hex: 0xF1B8AD)
    static let checkEdge = Color(hex: 0xF35342)
    // The site draws every arrow at 80% opacity.
    static let engineArrow = Color.white.opacity(0.8)
    /// The other lines fade with their rank, so the order reads at a glance.
    static func engineArrow(rank: Int) -> Color {
        rank <= 1 ? engineArrow : Color.white.opacity(max(0.22, 0.45 - Double(rank - 2) * 0.08))
    }
    static let threatArrow = Color(hex: 0x7D65A9).opacity(0.8)
    static let userArrow = Color(hex: 0xF5B83D).opacity(0.85)
    static let userMark = Color(hex: 0xFF4D31).opacity(0.75)
    static let legalDot = Color.black.opacity(0.2)
}
