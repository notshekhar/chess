import AVFoundation

/// taketaketake.com's board sounds (app/Sounds, copied from the site for
/// personal use), played the way the site plays them: one sound per move,
/// picked by what the move did.
enum Sound: String, CaseIterable {
    case move, capture, castle, check, checkmate, promotion
    case brilliantStart = "brilliant-move-start"
    case brilliant
    case cinematicStart = "cinematic-move-start"
    case cinematicLand = "cinematic-move-land"
    case gameStart = "game-start"
    case lowOnTime = "low-on-time"

    /// The site's order: checkmate, then check, promotion, castling, capture.
    static func of(_ ply: Ply) -> Sound {
        if ply.mate { return .checkmate }
        if ply.check { return .check }
        if ply.san.contains("=") { return .promotion }
        if ply.san.hasPrefix("O-O") { return .castle }
        if ply.san.contains("x") { return .capture }
        return .move
    }
}

/// Plays the sounds, preloaded so a move sounds the instant it lands.
@MainActor
final class SoundPlayer {
    /// A clock dropping to this many seconds or below plays the low-time warning.
    static let lowTime = 20

    /// Screenshot runs stay quiet without touching the user's sound setting.
    var silent = false
    private var players: [Sound: AVAudioPlayer] = [:]
    private var pending: DispatchWorkItem?

    init(set: SoundSet = .builtIn) { use(set) }

    /// Loads a set: its own file for each everyday sound it has, the built-in
    /// file for everything else (always for the brilliant and cinematic sounds).
    func use(_ set: SoundSet) {
        let builtIn = Self.folder()
        players = [:]
        for sound in Sound.allCases {
            guard let url = set.file(for: sound) ?? builtIn?.appendingPathComponent(sound.rawValue + ".wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.prepareToPlay()
            players[sound] = player
        }
    }

    /// Where a sound is being played from, for the Appearance panel and the self-check.
    func source(of sound: Sound) -> URL? { players[sound]?.url }

    /// How many of the sounds were found and decoded.
    var loadedCount: Int { players.count }

    /// Plays a sound, cancelling a brilliant move's landing still to come.
    func play(_ sound: Sound) {
        pending?.cancel()
        pending = nil
        guard !silent, let player = players[sound] else { return }
        player.currentTime = 0
        player.play()
    }

    /// A celebrated move: the run-up now, the landing when the piece arrives
    /// (the site stops the run-up as the landing starts).
    func playFlight(_ start: Sound, then land: Sound, after delay: TimeInterval) {
        play(start)
        guard !silent else { return }
        let landing = DispatchWorkItem { [weak self] in
            self?.players[start]?.stop()
            self?.players[land]?.currentTime = 0
            self?.players[land]?.play()
        }
        pending = landing
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: landing)
    }

    /// The bundled sounds in the app, or app/Sounds in a dev checkout.
    private static func folder() -> URL? {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let candidates = [
            ProcessInfo.processInfo.environment["CHESS_SOUNDS"].map { URL(fileURLWithPath: $0) },
            Bundle.main.resourceURL?.appendingPathComponent("Sounds"),
            cwd.appendingPathComponent("Sounds"),
            cwd.appendingPathComponent("app/Sounds"),
        ]
        return candidates.compactMap { $0 }.first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("move.wav").path)
        }
    }
}
