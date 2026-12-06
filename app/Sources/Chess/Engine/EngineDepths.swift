import Foundation

/// How deep Stockfish searches, set in Settings and shared by the window and
/// the menu bar app: the live engine, how far "Go deeper" goes, the eval
/// bar's quiet search with the engine off, and the review.
struct EngineDepths: Equatable {
    var engine: Int
    var deeper: Int
    var evalBar: Int
    var review: Int

    /// The depths the app has always used.
    static let standard = EngineDepths(engine: 18, deeper: 20, evalBar: 18, review: 18)

    // Shallower than these the numbers stop meaning much. Each ply deeper
    // roughly doubles the time: depth 30 already takes minutes on a laptop
    // for a live search. "Go deeper" may go further, since you ask for it once.
    static let liveRange = 10...30
    static let deeperRange = 11...40
    /// chess-engine's own limits for a review (internal/server/reviewer.go).
    /// Measured on a 93-ply game on this Mac: 14 → 10 s, 18 → 32 s, 22 → 2 min 17 s.
    static let reviewRange = 10...24

    /// Each depth kept in its range, and "Go deeper" always deeper than the engine's own stop.
    func adjusted() -> EngineDepths {
        let engine = Self.clamp(engine, Self.liveRange)
        return EngineDepths(engine: engine, deeper: Self.clamp(max(deeper, engine + 1), Self.deeperRange),
                            evalBar: Self.clamp(evalBar, Self.liveRange), review: Self.clamp(review, Self.reviewRange))
    }

    private static func clamp(_ n: Int, _ range: ClosedRange<Int>) -> Int { min(max(n, range.lowerBound), range.upperBound) }

    // MARK: Saved in the user's defaults

    private static let keys = (engine: "depthEngine", deeper: "depthDeeper", evalBar: "depthEvalBar", review: "depthReview")

    static func saved(in defaults: UserDefaults = .standard) -> EngineDepths {
        func read(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        return EngineDepths(engine: read(keys.engine, standard.engine), deeper: read(keys.deeper, standard.deeper),
                            evalBar: read(keys.evalBar, standard.evalBar), review: read(keys.review, standard.review)).adjusted()
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(engine, forKey: Self.keys.engine)
        defaults.set(deeper, forKey: Self.keys.deeper)
        defaults.set(evalBar, forKey: Self.keys.evalBar)
        defaults.set(review, forKey: Self.keys.review)
    }
}

extension EngineDepths {
    func with(engine: Int) -> EngineDepths { var d = self; d.engine = engine; return d }
    func with(deeper: Int) -> EngineDepths { var d = self; d.deeper = deeper; return d }
    func with(evalBar: Int) -> EngineDepths { var d = self; d.evalBar = evalBar; return d }
    func with(review: Int) -> EngineDepths { var d = self; d.review = review; return d }
}
