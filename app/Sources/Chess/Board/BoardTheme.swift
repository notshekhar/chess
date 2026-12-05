import SwiftUI

/// Board colours. Each theme is tuned for the app's dark chrome, and its
/// last-move tint is chosen to read on both square colours.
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

    static let violet = BoardTheme(id: "violet", label: "Violet", light: Color(hex: 0xC3C0EA), dark: Color(hex: 0x6B55C9),
                                   moveOnLight: Color(hex: 0xEFB4E6), moveOnDark: Color(hex: 0xD98AD8))
    static let lilac = BoardTheme(id: "lilac", label: "Lilac", light: Color(hex: 0xCDC5DE), dark: Color(hex: 0x8E7DB8),
                                  moveOnLight: Color(hex: 0xCFC5FF), moveOnDark: Color(hex: 0xA897F2))
    static let walnut = BoardTheme(id: "walnut", label: "Walnut", light: Color(hex: 0xD9C09A), dark: Color(hex: 0xA3734E),
                                   moveOnLight: Color(hex: 0xA5BC62), moveOnDark: Color(hex: 0x86A046))
    static let graphite = BoardTheme(id: "graphite", label: "Graphite", light: Color(hex: 0xC0C0C6), dark: Color(hex: 0x5E5E68),
                                     moveOnLight: Color(hex: 0xAFC8F2), moveOnDark: Color(hex: 0x8CAEE2))

    static let all = [violet, lilac, walnut, graphite]
    static func named(_ id: String?) -> BoardTheme { all.first { $0.id == id } ?? violet }
}

/// Colours drawn on top of any theme.
enum BoardInk {
    static let checkCenter = Color(hex: 0xF1B8AD)
    static let checkEdge = Color(hex: 0xF35342)
    // Arrows stay translucent so the pieces under them read.
    static let engineArrow = Color.white.opacity(0.8)
    static let threatArrow = Color(hex: 0x7D65A9).opacity(0.8)
    static let userArrow = Color(hex: 0xF5B83D).opacity(0.85)
    static let userMark = Color(hex: 0xFF4D31).opacity(0.75)
    static let legalDot = Color.black.opacity(0.2)
}
