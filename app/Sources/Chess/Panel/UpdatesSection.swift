import SwiftUI

/// Settings › Updates: the running version, what the updater is doing, one
/// button for the next step, and the automatic-check switch.
struct UpdatesSection: View {
    @Bindable private var updater = Updater.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "UPDATES")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chess \(updater.current?.description ?? "dev build")").font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text)
                    Text(status).font(Theme.ui(11)).foregroundStyle(statusTint).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if case .downloading(_, let fraction) = updater.phase {
                    UpdateProgressBar(fraction: fraction).frame(width: 96)
                } else if updater.canInstall {
                    Button(actionTitle) { Task { await updater.advance() } }
                        .buttonStyle(FlatButtonStyle(prominent: true))
                        .disabled(updater.phase == .checking)
                }
            }
            HStack {
                Text("Check for updates automatically").font(Theme.ui(12.5)).foregroundStyle(Theme.text)
                Spacer()
                Switch(isOn: $updater.checksAutomatically)
            }
            Hint("Updates come from the same GitHub release the installer uses. The download is checked against its sha256 before anything changes, and Chess restarts into the new version when you say so.")
        }
        .animation(Theme.snap, value: updater.phase)
    }

    private var status: String {
        guard updater.canInstall else { return "Updates work from the installed app, not `swift run`." }
        switch updater.phase {
        case .idle: return updater.checksAutomatically ? "Checks GitHub every few hours." : "Automatic checks are off."
        case .checking: return "Checking GitHub…"
        case .upToDate: return "Up to date" + (updater.lastChecked.map { " · checked \($0.formatted(.relative(presentation: .named)))" } ?? "")
        case .available(let r): return "Version \(r.version) is out."
        case .downloading(let r, let f): return "Downloading \(r.version) · \(Int(f * 100))%"
        case .ready(let s): return "\(s.release.version) is ready. Chess restarts into it."
        case .failed(let message): return message
        }
    }

    private var statusTint: Color {
        switch updater.phase {
        case .failed: Theme.fail
        case .available, .ready: Theme.accentSoft
        default: Theme.dim
        }
    }

    private var actionTitle: String {
        switch updater.phase {
        case .available(let r): "Update to \(r.version)"
        case .ready: "Restart to Update"
        case .failed: "Try Again"
        default: "Check Now"
        }
    }
}

/// A thin violet bar that fills as the download goes.
struct UpdateProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.well)
                Capsule().fill(Theme.accent).frame(width: max(6, geo.size.width * fraction))
            }
        }
        .frame(height: 6)
        .animation(.linear(duration: 0.15), value: fraction)
    }
}

/// The menu bar app's nudge once a new version is known; one click per step.
struct UpdatePill: View {
    private var updater = Updater.shared

    var body: some View {
        if updater.newVersion != nil {
            Button { Task { await updater.advance() } } label: {
                Text(title).font(Theme.caps(9.5)).tracking(0.6)
                    .foregroundStyle(Theme.chipText)
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(Capsule().fill(Theme.accentSoft))
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("A new version of Chess is out")
        }
    }

    private var title: String {
        switch updater.phase {
        case .downloading(_, let f): "\(Int(f * 100))%"
        case .ready: "RESTART"
        default: "UPDATE \(updater.newVersion?.version.description ?? "")"
        }
    }
}

extension AppState {
    /// The app menu's "Check for Updates…": Settings › Updates, then the next step.
    func showUpdates() {
        MainWindow.show(self)
        open(.settings)
        settingsSection = .updates
        Task { await Updater.shared.advance() }
    }
}
