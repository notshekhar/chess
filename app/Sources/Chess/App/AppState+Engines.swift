import SwiftUI

/// The engines to choose from (Settings > Engines): what's installed,
/// downloads with their progress, and which engine each job runs on.
extension AppState {
    /// Engines ready to pick for a job.
    var installedEngines: [EngineInfo] { engineList.filter(\.installed) }

    func engineInfo(_ id: String) -> EngineInfo? { engineList.first { $0.id == id } }

    /// The engine the board's search runs on: the analysis pick with the
    /// engine on, the eval bar's with only the bar searching.
    var searchEngine: String { live.enabled ? picks.analysis : picks.evalBar }

    /// Which build of an engine answers for it, so a search by an older build
    /// (before an update, or a brew upgrade) isn't reused; nil until known.
    func engineBuild(_ id: String) -> String? {
        id == EnginePicks.installed ? engineName : engineInfo(id)?.version
    }

    /// What the engine card calls the engine searching, the one that
    /// answered (a removed pick falls back): the installed Stockfish by the
    /// name it gives itself, the preview by its build, others by their name
    /// (Lite calls itself "… WASM Multithreaded", too long for the card).
    var searchingName: String? {
        let id = live.analysis?.engine ?? searchEngine
        guard id != EnginePicks.installed, let info = engineInfo(id), info.installed else { return engineName }
        return info.updates ? info.version ?? info.name : info.name
    }

    func loadEngines() {
        Task {
            if let list = try? await client.call("engines", as: [EngineInfo].self) { engineList = list }
        }
    }

    /// Downloads an engine, or the newest build of the preview.
    func installEngine(_ id: String) {
        guard downloads[id] == nil else { return }
        downloads[id] = EngineDownload()
        engineFailures[id] = nil
        Task {
            do {
                _ = try await client.call("installEngine", ["id": id], as: EngineInfo.self)
            } catch {
                // A cancelled download already left downloads.
                if downloads[id] != nil { engineFailures[id] = error.localizedDescription }
            }
            downloads[id] = nil
            for board in AppState.boards { board.loadEngines() }
        }
    }

    /// Stops a download; an engine already there stays as it was.
    func cancelInstall(_ id: String) {
        downloads[id] = nil
        client.fire("cancelInstall", ["id": id])
    }

    /// Deletes a downloaded engine; jobs on it go back to the installed Stockfish.
    func removeEngine(_ id: String) {
        Task {
            _ = try? await client.call("removeEngine", ["id": id], as: EngineInfo.self)
            setPicks(picks.without(id))
            for board in AppState.boards { board.loadEngines() }
        }
    }

    func received(_ progress: EngineProgress) {
        guard downloads[progress.id] != nil else { return }
        downloads[progress.id] = EngineDownload(done: progress.done, total: progress.total)
    }

    /// Settings picked an engine for a job: saved, and every board searches on it.
    func setPicks(_ next: EnginePicks) {
        next.save()
        for board in AppState.boards { board.usePicks(next) }
    }

    func usePicks(_ next: EnginePicks) {
        guard picks != next else { return }
        picks = next
        analyse()
    }
}
