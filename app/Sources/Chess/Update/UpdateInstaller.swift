import CryptoKit
import Foundation

/// A downloaded, checked app waiting beside the installed one for a restart.
struct StagedUpdate: Equatable {
    let release: Release
    let app: URL
    let staging: URL
}

/// Does what install.sh does, from inside the app: download the release zip,
/// check its sha256, unpack it, and — once the app has quit — swap the bundle
/// and open the new one.
struct UpdateInstaller {
    let source: UpdateSource
    /// The installed app being replaced.
    let installed: URL

    /// Unpacks next to the installed app, so the final swap is a rename on
    /// one disk and a missing write permission shows before any download.
    var staging: URL {
        installed.deletingLastPathComponent().appendingPathComponent(".\(installed.deletingPathExtension().lastPathComponent)-update")
    }

    func stage(_ release: Release, from feed: ReleaseFeed, progress: @escaping @Sendable (Double) -> Void) async throws -> StagedUpdate {
        let dir = try freshStagingDir()
        do {
            let zip = dir.appendingPathComponent(source.asset)
            let sum = dir.appendingPathComponent(source.asset + ".sha256")
            try await feed.download(release.checksum, to: sum, progress: { _ in })
            try await feed.download(release.zip, to: zip, progress: progress)
            try verify(zip, against: sum)
            let app = try unpack(zip, into: dir.appendingPathComponent("unpacked"))
            try check(app, is: release.version)
            return StagedUpdate(release: release, app: app, staging: dir)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }

    /// Starts a detached script that waits for `pid` to exit, puts the new
    /// app in place (the old one comes back if that fails) and, when asked,
    /// opens it. The caller quits right after.
    func swap(_ update: StagedUpdate, after pid: Int32, relaunch: Bool) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", Self.swapScript, "swap", String(pid), installed.path, update.app.path,
                             update.staging.path, relaunch ? "1" : "0"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private static let swapScript = #"""
    pid="$1" app="$2" new="$3" staging="$4" relaunch="$5"
    while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
    previous="$staging/previous.app"
    if mv "$app" "$previous"; then
        mv "$new" "$app" || mv "$previous" "$app"
    fi
    xattr -dr com.apple.quarantine "$app" 2>/dev/null
    rm -rf "$staging"
    if [ "$relaunch" = 1 ]; then open "$app"; fi
    """#

    private func freshStagingDir() throws -> URL {
        let fm = FileManager.default
        try? fm.removeItem(at: staging)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        } catch {
            throw UpdateError.notWritable(installed.deletingLastPathComponent().path)
        }
        return staging
    }

    private func verify(_ zip: URL, against sumFile: URL) throws {
        let expected = (try? String(contentsOf: sumFile, encoding: .utf8))?
            .split(whereSeparator: \.isWhitespace).first.map { $0.lowercased() }
        let data = try Data(contentsOf: zip, options: .mappedIfSafe)
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == expected else { throw UpdateError.checksumMismatch }
    }

    private func unpack(_ zip: URL, into dir: URL) throws -> URL {
        try Shell.run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
        let name = installed.lastPathComponent
        let app = dir.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: app.path) else { throw UpdateError.badBundle("no \(name) in the zip") }
        return app
    }

    /// Same app, the version the release promised.
    private func check(_ app: URL, is version: AppVersion) throws {
        guard let info = Bundle(url: app)?.infoDictionary else { throw UpdateError.badBundle("no Info.plist") }
        guard info["CFBundleIdentifier"] as? String == source.bundleID else { throw UpdateError.badBundle("another app's id") }
        let found = (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
        guard found == version else { throw UpdateError.badBundle("version \(found?.description ?? "?"), expected \(version)") }
    }
}
