import Foundation

/// The depths from Settings: kept in range, saved and read back, and the
/// one the board searches to follows the engine switch and Go deeper.
extension SelfCheck {
    static func depthsFollowTheSettings() {
        let wild = EngineDepths(engine: 35, deeper: 12, evalBar: 2, review: 40).adjusted()
        check(wild == EngineDepths(engine: 30, deeper: 31, evalBar: 10, review: 24),
              "depths are kept in range and Go deeper stays deeper: \(wild)")

        let suite = "chess-selfcheck-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { return check(false, "a scratch defaults domain opens") }
        defer { defaults.removePersistentDomain(forName: suite) }
        check(EngineDepths.saved(in: defaults) == .standard, "with nothing saved the depths are the standard ones")
        let mine = EngineDepths(engine: 14, deeper: 26, evalBar: 12, review: 20)
        mine.save(in: defaults)
        check(EngineDepths.saved(in: defaults) == mine, "saved depths read back")

        let state = AppState.shared
        let before = (state.depths, state.live.enabled, state.live.wentDeeper)
        defer { (state.depths, state.live.enabled, state.live.wentDeeper) = before }
        state.depths = mine
        state.live.enabled = true
        state.live.wentDeeper = false
        check(state.searchDepth == 14, "the engine searches to its depth: \(state.searchDepth)")
        state.live.wentDeeper = true
        check(state.searchDepth == 26 && !state.canGoDeeper, "Go deeper searches to its own depth, once")
        state.live.wentDeeper = false
        state.live.enabled = false
        check(state.searchDepth == 12, "with the engine off the eval bar searches to its depth: \(state.searchDepth)")
    }
}
