import AppKit
import SwiftUI

/// One place for how the board looks and sounds: the board colours, the
/// pieces and the sounds, built-in and your own. The brilliant and cinematic
/// sounds are not part of a sound set; they always stay the built-in ones.
extension AppState {
    static let boardKey = "boardTheme"
    static let piecesKey = "pieceSet"
    static let soundsKey = "soundSet"

    var boardThemes: [BoardTheme] { BoardTheme.builtIn + customBoards }

    /// Reads your sets from disk and puts back the ones you last picked.
    func loadAppearance() {
        reloadSets()
        let defaults = UserDefaults.standard
        theme = boardThemes.first { $0.id == defaults.string(forKey: Self.boardKey) } ?? BoardTheme.builtIn[0]
        pieceSet = pieceSets.first { $0.id == defaults.string(forKey: Self.piecesKey) } ?? .builtIn
        soundSet = soundSets.first { $0.id == defaults.string(forKey: Self.soundsKey) } ?? .builtIn
    }

    /// The settings are saved as they change, by whichever board changed
    /// them; the menu bar app reads them again each time it shows.
    func reloadSettings() {
        loadAppearance()
        let defaults = UserDefaults.standard
        soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        lineArrows = defaults.bool(forKey: "lineArrows")
        showBookMoves = defaults.bool(forKey: "showBookMoves")
        showLines(Self.savedLineCount)
        useDepths(EngineDepths.saved())
        usePicks(EnginePicks.saved())
        let bar = defaults.bool(forKey: "evalBarOnly")
        if bar != evalBarOnly { setEvalBarOnly(bar) }
    }

    private func reloadSets() {
        customBoards = appearance.boards()
        pieceSets = [.builtIn] + appearance.pieceSets()
        soundSets = [.builtIn] + appearance.soundSets()
    }

    func openSettings() {
        if page != .settings { pageBeforeSettings = page }
        turn(to: .settings)
    }

    /// Back to the page you came from.
    func closeSettings() {
        editingBoard = nil
        if page == .settings { turn(to: pageBeforeSettings) }
    }

    // MARK: Boards

    /// Adds a board of your own, or replaces the one with its id, and uses it.
    func saveBoard(_ board: BoardTheme) {
        var boards = customBoards.filter { $0.id != board.id }
        boards.append(board)
        guard persist(boards) else { return }
        theme = board
    }

    func deleteBoard(_ board: BoardTheme) {
        guard board.isCustom, persist(customBoards.filter { $0.id != board.id }) else { return }
        if theme.id == board.id { theme = BoardTheme.builtIn[0] }
    }

    private func persist(_ boards: [BoardTheme]) -> Bool {
        do {
            try appearance.saveBoards(boards)
            customBoards = boards
            return true
        } catch {
            notice = "Couldn't save the board: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: Pieces and sounds

    /// Asks for a folder with all twelve pieces, copies it in and uses it.
    func importPieces() {
        guard let folder = chooseFolder("Choose a folder with wK wQ wR wB wN wP bK bQ bR bB bN bP (.svg or .png)") else { return }
        attempt { pieceSet = try appearance.importPieces(from: folder) }
    }

    /// Asks for a folder of sounds, copies it in and uses it.
    func importSounds() {
        guard let folder = chooseFolder("Choose a folder with move, capture, castle, check, checkmate, promotion, game-start or low-on-time sounds") else { return }
        attempt {
            soundSet = try appearance.importSounds(from: folder)
            previewSounds()
        }
    }

    func choose(_ set: SoundSet) {
        soundSet = set
        previewSounds()
    }

    func delete(_ set: PieceSet) {
        guard let folder = set.folder else { return }
        attempt {
            try appearance.delete(folder)
            PieceImages.forget(set)
            if pieceSet == set { pieceSet = .builtIn }
        }
    }

    func delete(_ set: SoundSet) {
        guard let folder = set.folder else { return }
        attempt {
            try appearance.delete(folder)
            if soundSet == set { soundSet = .builtIn }
        }
    }

    /// Plays a sound from the set in use, so picking one lets you hear it.
    func previewSounds(_ sound: Sound = .move) {
        if soundEnabled { sounds.play(sound) }
    }

    /// Runs a change to your sets, re-reads them, and says what went wrong if it failed.
    private func attempt(_ change: () throws -> Void) {
        do { try change() } catch { notice = error.localizedDescription }
        reloadSets()
    }

    private func chooseFolder(_ message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = message
        panel.prompt = "Add"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
