import AppKit
import Foundation
import Observation

/// The in-app updater: checks GitHub on launch and every few hours, and on
/// request downloads the new version, then restarts into it.
@MainActor
@Observable
final class Updater {
    static let shared = Updater(feed: GitHubFeed(source: .app), source: .app, installed: Bundle.main.bundleURL)

    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case downloading(Release, Double)
        case ready(StagedUpdate)
        case failed(String)
    }

    private(set) var phase = Phase.idle
    private(set) var lastChecked: Date?
    var checksAutomatically: Bool {
        didSet { UserDefaults.standard.set(checksAutomatically, forKey: Self.autoKey) }
    }

    let current = AppVersion.current
    /// `swift run` has no app bundle to replace.
    var canInstall: Bool { installer.installed.pathExtension == "app" }

    /// Often enough to hear of a release the same day, rare enough to stay
    /// far under GitHub's 60 anonymous calls an hour.
    private static let interval: TimeInterval = 6 * 60 * 60
    private static let autoKey = "updates.checkAutomatically"

    private let feed: ReleaseFeed
    private let installer: UpdateInstaller
    private var timer: Timer?

    init(feed: ReleaseFeed, source: UpdateSource, installed: URL) {
        self.feed = feed
        installer = UpdateInstaller(source: source, installed: installed)
        checksAutomatically = UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true
    }

    /// The new version once one is known, for menus and badges.
    var newVersion: Release? {
        switch phase {
        case .available(let r), .downloading(let r, _): r
        case .ready(let staged): staged.release
        default: nil
        }
    }

    /// Checks soon after launch, then on a timer, while automatic checks are on.
    func start() {
        guard canInstall, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkInBackground() }
        }
        Task {
            try? await Task.sleep(for: .seconds(5))
            checkInBackground()
        }
    }

    func checkInBackground() {
        guard checksAutomatically, newVersion == nil else { return }
        Task { await check(quietly: true) }
    }

    /// The next step from wherever the updater is: check, download, restart.
    func advance() async {
        switch phase {
        case .available: await download()
        case .ready: restart()
        case .checking, .downloading: break
        case .idle, .upToDate, .failed: await check()
        }
    }

    /// Asks GitHub for the latest release. A quiet check keeps errors to itself.
    func check(quietly: Bool = false) async {
        switch phase {
        case .checking, .downloading, .ready: return
        default: break
        }
        phase = .checking
        do {
            let release = try await feed.latest()
            lastChecked = Date()
            let isNewer = current.map { release.version > $0 } ?? true
            phase = isNewer ? .available(release) : .upToDate
        } catch {
            phase = quietly ? .idle : .failed(error.localizedDescription)
        }
    }

    /// Downloads and checks the update; `restart()` then puts it in place.
    func download() async {
        guard case .available(let release) = phase else { return }
        phase = .downloading(release, 0)
        do {
            let staged = try await installer.stage(release, from: feed) { [weak self] fraction in
                Task { @MainActor in self?.showProgress(fraction) }
            }
            phase = .ready(staged)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func showProgress(_ fraction: Double) {
        if case .downloading(let release, _) = phase { phase = .downloading(release, fraction) }
    }

    /// Quits, swaps in the downloaded app and opens it.
    func restart() {
        guard case .ready(let staged) = phase else { return }
        do {
            try installer.swap(staged, after: ProcessInfo.processInfo.processIdentifier, relaunch: true)
            NSApp.terminate(nil)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
