import Foundation

/// Which engine does each job, set in Settings beside each job's depth and
/// shared by the window and the menu bar app: the engine on the board (and
/// Go deeper), the eval bar's quiet search with the engine off, and the
/// review. Ids are chess-engine's (internal/engines); a pick that isn't
/// installed any more searches on the installed Stockfish.
struct EnginePicks: Equatable {
    var analysis: String
    var evalBar: String
    var review: String

    /// The Stockfish on this Mac, which every job used before there was a choice.
    static let installed = "stockfish"
    static let standard = EnginePicks(analysis: installed, evalBar: installed, review: installed)

    /// Jobs on a removed engine go back to the installed Stockfish.
    func without(_ id: String) -> EnginePicks {
        func keep(_ pick: String) -> String { pick == id ? Self.installed : pick }
        return EnginePicks(analysis: keep(analysis), evalBar: keep(evalBar), review: keep(review))
    }

    // MARK: Saved in the user's defaults

    private static let keys = (analysis: "engineAnalysis", evalBar: "engineEvalBar", review: "engineReview")

    static func saved(in defaults: UserDefaults = .standard) -> EnginePicks {
        func read(_ key: String) -> String { defaults.string(forKey: key) ?? installed }
        return EnginePicks(analysis: read(keys.analysis), evalBar: read(keys.evalBar), review: read(keys.review))
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(analysis, forKey: Self.keys.analysis)
        defaults.set(evalBar, forKey: Self.keys.evalBar)
        defaults.set(review, forKey: Self.keys.review)
    }
}

extension EnginePicks {
    func with(analysis: String) -> EnginePicks { var p = self; p.analysis = analysis; return p }
    func with(evalBar: String) -> EnginePicks { var p = self; p.evalBar = evalBar; return p }
    func with(review: String) -> EnginePicks { var p = self; p.review = review; return p }
}

/// One engine chess-engine offers (engines in the protocol).
struct EngineInfo: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let detail: String
    let size: String?
    let installed: Bool
    /// What the engine calls itself, once installed: "Stockfish dev-20261206-4b89b17c".
    let version: String?
    /// A program it needs that this Mac lacks: "node".
    let needs: String?

    /// The development build, which gets newer every day: it can be updated.
    var updates: Bool { id == "sf-preview" }
    var removable: Bool { id != EnginePicks.installed }
}

/// A download under way, as engineProgress events report it.
struct EngineDownload: Equatable {
    var done: Int64 = 0
    var total: Int64 = 0
    var share: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
}

struct EngineProgress: Codable {
    let id: String
    let done: Int64
    let total: Int64
}
