import SwiftUI

/// Settings > Engines: every engine on offer, to download, update or remove,
/// and which jobs each one does.
struct EnginesSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "STOCKFISH VERSIONS")
            Hint("Official builds from Stockfish's GitHub, and the Lite build from its npm package. Pick which one analyses, fills the eval bar and reviews in Engine and Review; each job keeps its own depth.")
            VStack(spacing: 6) {
                ForEach(state.engineList) { EngineRow(info: $0) }
            }
            Hint("Downloads live in ~/.chess/engines. A job whose engine you remove goes back to the installed Stockfish.")
        }
        .onAppear { state.loadEngines() }
    }
}

private struct EngineRow: View {
    @Environment(AppState.self) private var state
    let info: EngineInfo

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(info.name).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text)
                    if !jobs.isEmpty { Tag(text: jobs, colour: Theme.accentSoft) }
                }
                Text(info.detail).font(Theme.ui(11)).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
                if let failure = state.engineFailures[info.id] {
                    Text(failure).font(Theme.ui(11)).foregroundStyle(Theme.fail).lineLimit(2)
                } else if info.installed, let version = info.version, version != info.name {
                    Text(version).font(Theme.ui(11)).foregroundStyle(Theme.dim).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            actions
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well))
    }

    /// The jobs this engine does now: "Analysis · Review".
    private var jobs: String {
        let picks = state.picks
        let named = [("Analysis", picks.analysis), ("Eval bar", picks.evalBar), ("Review", picks.review)]
        return named.filter { $0.1 == info.id && info.installed }.map(\.0).joined(separator: " · ")
    }

    @ViewBuilder private var actions: some View {
        if let download = state.downloads[info.id] {
            DownloadBar(download: download) { state.cancelInstall(info.id) }
        } else if info.id == EnginePicks.installed {
            Tag(text: info.installed ? "On this Mac" : "Not found: brew install stockfish", colour: info.installed ? Theme.good : Theme.fail)
        } else if info.needs == "node" {
            Tag(text: "Needs Node.js", colour: Theme.fail).help("brew install node, then come back")
        } else if info.installed {
            HStack(spacing: 6) {
                if info.updates {
                    Button("Update") { state.installEngine(info.id) }.buttonStyle(FlatButtonStyle())
                        .help("Download today's build")
                }
                Button { state.removeEngine(info.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(IconButtonStyle()).help("Remove \(info.name)")
            }
        } else {
            Button(info.size.map { "Download · \($0)" } ?? "Download") { state.installEngine(info.id) }
                .buttonStyle(FlatButtonStyle(prominent: true))
        }
    }
}

/// A download's progress, with a way to stop it.
private struct DownloadBar: View {
    let download: EngineDownload
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.raised)
                Capsule().fill(Theme.accent).frame(width: 110 * download.share)
            }
            .frame(width: 110, height: 5)
            .animation(Theme.snap, value: download.share)
            Text("\(Int(download.share * 100))%").font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.dim).frame(width: 32, alignment: .trailing)
            Button(action: cancel) { Image(systemName: "xmark") }
                .buttonStyle(IconButtonStyle()).help("Stop the download")
        }
    }
}

/// A small coloured label.
private struct Tag: View {
    let text: String
    let colour: Color

    var body: some View {
        Text(text).font(Theme.ui(10.5, .medium)).foregroundStyle(colour)
            .padding(.horizontal, 6).frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(colour.opacity(0.14)))
    }
}
