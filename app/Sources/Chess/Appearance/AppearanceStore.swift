import Foundation

/// Where your own boards, pieces and sounds live, all under ~/.chess (or
/// $CHESS_HOME): board themes in boards.json, piece and sound sets as
/// folders copied in, so they outlast the folder you picked.
struct AppearanceStore {
    let home: URL

    init(home: URL = GameStore.home) { self.home = home }

    enum Failure: Error, LocalizedError {
        case missing(String, [String])
        case empty(String)
        var errorDescription: String? {
            switch self {
            case .missing(let folder, let names): "\(folder) is missing \(names.joined(separator: ", "))."
            case .empty(let folder): "\(folder) has no sounds named move, capture, castle, check, checkmate, promotion, game-start or low-on-time."
            }
        }
    }

    private var boardsFile: URL { home.appendingPathComponent("boards.json") }
    private var piecesFolder: URL { home.appendingPathComponent("pieces") }
    private var soundsFolder: URL { home.appendingPathComponent("sounds") }

    // MARK: Boards

    func boards() -> [BoardTheme] {
        guard let data = try? Data(contentsOf: boardsFile) else { return [] }
        return (try? JSONDecoder().decode([BoardTheme].self, from: data)) ?? []
    }

    func saveBoards(_ boards: [BoardTheme]) throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(boards).write(to: boardsFile, options: .atomic)
    }

    // MARK: Pieces and sounds

    func pieceSets() -> [PieceSet] {
        folders(in: piecesFolder).map { PieceSet(id: "custom-\($0.lastPathComponent)", name: $0.lastPathComponent, folder: $0) }
    }

    func soundSets() -> [SoundSet] {
        folders(in: soundsFolder).map { SoundSet(id: "custom-\($0.lastPathComponent)", name: $0.lastPathComponent, folder: $0) }
    }

    /// Copies a folder holding all twelve pieces in; returns the new set.
    func importPieces(from folder: URL) throws -> PieceSet {
        let missing = PieceSet.codes.filter { code in
            !PieceSet.imageTypes.contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(code).\($0)").path) }
        }
        guard missing.isEmpty else { throw Failure.missing(folder.lastPathComponent, missing) }
        let copy = try copyIn(folder, to: piecesFolder, keeping: PieceSet.imageTypes)
        return PieceSet(id: "custom-\(copy.lastPathComponent)", name: copy.lastPathComponent, folder: copy)
    }

    /// Copies a folder of sounds in (any of the replaceable ones); returns the new set.
    func importSounds(from folder: URL) throws -> SoundSet {
        let names = Set(Sound.replaceable.map(\.rawValue))
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard found.contains(where: { names.contains($0.deletingPathExtension().lastPathComponent) }) else {
            throw Failure.empty(folder.lastPathComponent)
        }
        let copy = try copyIn(folder, to: soundsFolder, keeping: SoundSet.fileTypes)
        return SoundSet(id: "custom-\(copy.lastPathComponent)", name: copy.lastPathComponent, folder: copy)
    }

    func delete(_ folder: URL) throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func folders(in parent: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Copies the files of the given types into parent/<name>, with " 2", " 3"… if the name is taken.
    private func copyIn(_ folder: URL, to parent: URL, keeping types: [String]) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        var target = parent.appendingPathComponent(folder.lastPathComponent)
        var n = 2
        while fm.fileExists(atPath: target.path) {
            target = parent.appendingPathComponent("\(folder.lastPathComponent) \(n)")
            n += 1
        }
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        for file in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where types.contains(file.pathExtension.lowercased()) {
            try fm.copyItem(at: file, to: target.appendingPathComponent(file.lastPathComponent))
        }
        return target
    }
}
