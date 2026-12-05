import Foundation

/// A set of board sounds: the built-in ones, or files of your own copied into
/// ~/.chess/sounds/<name>/. Only the everyday sounds can be replaced; the
/// brilliant and cinematic run-ups and landings are always the built-in ones.
struct SoundSet: Identifiable, Equatable {
    let id: String
    let name: String
    /// Where your files are; nil for the built-in set.
    let folder: URL?

    static let builtIn = SoundSet(id: "classic", name: "Classic", folder: nil)
    static let fileTypes = ["wav", "mp3", "m4a", "aiff", "caf"]

    var isCustom: Bool { folder != nil }

    /// Your file for a sound, if this set has one and the sound may be replaced.
    func file(for sound: Sound) -> URL? {
        guard let folder, sound.isReplaceable else { return nil }
        return Self.fileTypes.map { folder.appendingPathComponent("\(sound.rawValue).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}

extension Sound {
    /// The everyday sounds a set of your own may replace.
    static let replaceable: [Sound] = [.move, .capture, .castle, .check, .checkmate, .promotion, .gameStart, .lowOnTime]

    var isReplaceable: Bool { Self.replaceable.contains(self) }

    /// How the sound is named in the Appearance panel.
    var title: String {
        switch self {
        case .move: "Move"
        case .capture: "Capture"
        case .castle: "Castle"
        case .check: "Check"
        case .checkmate: "Checkmate"
        case .promotion: "Promotion"
        case .gameStart: "Game start"
        case .lowOnTime: "Low on time"
        case .brilliantStart, .brilliant, .cinematicStart, .cinematicLand: "Celebration"
        }
    }
}
