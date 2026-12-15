import CryptoKit
import Foundation

/// The updater end to end, without the network: a fake release zip on disk,
/// an "installed" app in a temp folder, the real download, checksum, unpack
/// and swap script.
extension SelfCheck {
    static func updaterInstallsReleases() {
        versionsCompare()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("chess-update-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try updateInstalls(in: root)
            try damagedDownloadIsRefused(in: root.appendingPathComponent("damaged"))
        } catch {
            check(false, "fake release fixtures: \(error)")
        }
    }

    private static func versionsCompare() {
        check(AppVersion("1.0.10")! > AppVersion("v1.0.9")!, "1.0.10 is newer than 1.0.9")
        check(AppVersion("v1.0.17")! == AppVersion("1.0.17.0")!, "v1.0.17 equals 1.0.17.0")
        check(AppVersion("nightly") == nil, "a tag that isn't a version is refused")
        let asset = UpdateSource.app.asset
        let json = #"{"tag_name":"v2.0.1","assets":[{"name":"\#(asset)","url":"https://x/1"},{"name":"\#(asset).sha256","url":"https://x/2"}]}"#
        let parsed = Release.parse(Data(json.utf8), asset: asset)
        check(parsed?.version == AppVersion("2.0.1") && parsed?.zip.absoluteString == "https://x/1", "reads a GitHub release")
        let noSum = #"{"tag_name":"v2.0.1","assets":[{"name":"\#(asset)","url":"https://x/1"}]}"#
        check(Release.parse(Data(noSum.utf8), asset: asset) == nil, "a release without a checksum is ignored")
    }

    private static func updateInstalls(in root: URL) throws {
        let installed = try fakeApp(at: root.appendingPathComponent("Applications/Chess.app"), version: "0.1.0")
        let feed = try FakeFeed(root: root, version: "9.9.9", damaged: false)
        let updater = Updater(feed: feed, source: .app, installed: installed)

        _ = waitFor { await updater.check() }
        check(updater.newVersion?.version == AppVersion("9.9.9"), "finds the newer release: \(updater.phase)")
        _ = waitFor { await updater.download() }
        guard case .ready(let staged) = updater.phase else { return check(false, "downloads and checks it: \(updater.phase)") }

        let quitter = try Process.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["0.5"])
        try UpdateInstaller(source: .app, installed: installed).swap(staged, after: quitter.processIdentifier, relaunch: false)
        let swapped = spin { version(of: installed) == "9.9.9" && !FileManager.default.fileExists(atPath: staged.staging.path) }
        check(swapped, "swaps the app in once the old one quits: installed is \(version(of: installed) ?? "missing")")
    }

    private static func damagedDownloadIsRefused(in root: URL) throws {
        let installed = try fakeApp(at: root.appendingPathComponent("Applications/Chess.app"), version: "0.1.0")
        let feed = try FakeFeed(root: root, version: "9.9.9", damaged: true)
        let installer = UpdateInstaller(source: .app, installed: installed)
        let error = waitFor { () -> Error? in
            do { _ = try await installer.stage(feed.release, from: feed) { _ in }; return nil } catch { return error }
        }
        check(error.flatMap { $0 as? UpdateError } == .checksumMismatch, "a damaged download is refused")
        check(version(of: installed) == "0.1.0" && !FileManager.default.fileExists(atPath: installer.staging.path),
              "a refused download leaves the app and folder as they were")
    }

    /// The smallest bundle the updater accepts: an Info.plist.
    @discardableResult
    nonisolated fileprivate static func fakeApp(at app: URL, version: String) throws -> URL {
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": UpdateSource.app.bundleID, "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return app
    }

    nonisolated private static func version(of app: URL) -> String? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        let info = (try? Data(contentsOf: plist)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        return info?["CFBundleShortVersionString"] as? String
    }

    private static func waitFor<T>(_ work: @escaping @MainActor () async -> T) -> T? {
        var result: T?
        Task { @MainActor in result = await work() }
        _ = spin { result != nil }
        return result
    }

    private static func spin(until done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while !done() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        return done()
    }
}

/// A release on disk: a zipped fake app and its sha256, served as file URLs
/// through the real downloader.
private struct FakeFeed: ReleaseFeed {
    let release: Release

    init(root: URL, version: String, damaged: Bool) throws {
        let asset = UpdateSource.app.asset
        let build = root.appendingPathComponent("build")
        let app = try SelfCheck.fakeApp(at: build.appendingPathComponent("Chess.app"), version: version)
        let zip = build.appendingPathComponent(asset)
        try Shell.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path])
        let digest = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        let sum = build.appendingPathComponent(asset + ".sha256")
        try "\(damaged ? String(digest.reversed()) : digest)  \(asset)\n".write(to: sum, atomically: true, encoding: .utf8)
        release = Release(version: AppVersion(version)!, tag: "v\(version)", zip: zip, checksum: sum, notes: "", page: nil)
    }

    func latest() async throws -> Release { release }

    func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try await Download.file(URLRequest(url: url), to: file, progress: progress)
    }
}
