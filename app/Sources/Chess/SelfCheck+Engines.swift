import Foundation

/// The engine picked for each job: saved and read back, a removed engine's
/// jobs going back to the installed Stockfish, the board's search following
/// the engine switch, and chess-engine's engine list read as it sends it.
extension SelfCheck {
    static func enginePicksFollowTheSettings() {
        let suite = "chess-selfcheck-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { return check(false, "a scratch defaults domain opens") }
        defer { defaults.removePersistentDomain(forName: suite) }
        check(EnginePicks.saved(in: defaults) == .standard, "with nothing saved every job runs on the installed Stockfish")
        let mine = EnginePicks(analysis: "sf-preview", evalBar: "sf-19-lite", review: "sf-preview")
        mine.save(in: defaults)
        check(EnginePicks.saved(in: defaults) == mine, "saved picks read back")
        check(mine.without("sf-preview") == EnginePicks(analysis: "stockfish", evalBar: "sf-19-lite", review: "stockfish"),
              "removing an engine sends its jobs back to the installed Stockfish")

        let state = AppState.shared
        let before = (state.picks, state.live.enabled, state.downloads)
        defer { (state.picks, state.live.enabled, state.downloads) = before }
        state.picks = mine
        state.live.enabled = true
        check(state.searchEngine == "sf-preview", "the engine searches on the analysis pick")
        state.live.enabled = false
        check(state.searchEngine == "sf-19-lite", "with the engine off the eval bar searches on its own pick")

        state.downloads = ["sf-18": EngineDownload()]
        state.received(EngineProgress(id: "sf-18", done: 50, total: 200))
        state.received(EngineProgress(id: "sf-17", done: 10, total: 20))
        check(state.downloads["sf-18"]?.share == 0.25 && state.downloads["sf-17"] == nil,
              "progress moves a download under way and never starts one: \(state.downloads)")
        engineListReads()
    }

    /// As internal/engines sends it.
    private static func engineListReads() {
        let json = #"[{"id":"stockfish","name":"Installed Stockfish","detail":"","installed":true},"#
            + #"{"id":"sf-19-lite","name":"Stockfish 19 Lite","detail":"","size":"1.7 MB","installed":false,"needs":"node"},"#
            + #"{"id":"sf-preview","name":"Stockfish 20 preview","detail":"","size":"88 MB","installed":true,"version":"Stockfish dev-20261206-4b89b17c"}]"#
        guard let list = try? JSONDecoder().decode([EngineInfo].self, from: Data(json.utf8)) else {
            return check(false, "the engine list decodes")
        }
        check(list.map(\.installed) == [true, false, true] && list[1].needs == "node" && list[2].updates && !list[0].removable,
              "the engine list reads: installed, needs, the preview updates, the installed Stockfish stays")
        let old = #"{"fen":"f","depth":20,"nodes":1,"nps":1,"done":true,"lines":[]}"#
        let saved = try? JSONDecoder().decode(Analysis.self, from: Data(old.utf8))
        check(saved?.engineID == "stockfish", "a search saved before there was a choice was the installed Stockfish's")
    }
}
