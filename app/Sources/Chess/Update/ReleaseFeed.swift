import Foundation

/// Where releases are looked up and downloaded. GitHub in the app; a fake in
/// the self-check, so the install path runs without the network.
protocol ReleaseFeed: Sendable {
    func latest() async throws -> Release
    func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws
}

enum UpdateError: LocalizedError, Equatable {
    case noRelease
    case http(Int)
    case checksumMismatch
    case badBundle(String)
    case notWritable(String)
    case toolFailed(String)

    var errorDescription: String? {
        switch self {
        case .noRelease: "No release with a download was found."
        case .http(let code): "GitHub answered \(code)."
        case .checksumMismatch: "The download is damaged (checksum mismatch). Nothing was changed."
        case .badBundle(let why): "The downloaded app looks wrong: \(why). Nothing was changed."
        case .notWritable(let dir): "Can't write to \(dir). Re-run the installer to update."
        case .toolFailed(let tool): "\(tool) failed. Nothing was changed."
        }
    }
}

/// GitHub's releases API. Anonymous first; when that fails (a private repo, or
/// the 60-an-hour anonymous limit) it retries with the `gh` CLI's token if one
/// is signed in, as install.sh does.
struct GitHubFeed: ReleaseFeed {
    let source: UpdateSource

    func latest() async throws -> Release {
        let url = URL(string: "https://api.github.com/repos/\(source.repo)/releases/latest")!
        var (data, status) = try await get(url, token: nil)
        if status != 200, let token = GitHubToken.fromCLI() {
            (data, status) = try await get(url, token: token)
        }
        guard status == 200 else { throw status == 404 ? UpdateError.noRelease : UpdateError.http(status) }
        guard let release = Release.parse(data, asset: source.asset) else { throw UpdateError.noRelease }
        return release
    }

    func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        var request = URLRequest(url: url)
        // An asset's API URL answers with the file itself only when asked for bytes.
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        do {
            try await Download.file(request, to: file, progress: progress)
        } catch UpdateError.http(let code) where code == 404 || code == 403 {
            guard let token = GitHubToken.fromCLI() else { throw UpdateError.http(code) }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            try await Download.file(request, to: file, progress: progress)
        }
    }

    private func get(_ url: URL, token: String?) async throws -> (Data, Int) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// The token of a signed-in `gh`. A Finder-launched app has no PATH, so it
/// looks where Homebrew puts it.
enum GitHubToken {
    static func fromCLI() -> String? {
        let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
        guard let gh = candidates.first(where: FileManager.default.isExecutableFile) else { return nil }
        let out = try? Shell.run(gh, ["auth", "token"])
        let token = out?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return token.isEmpty ? nil : token
    }
}

/// A file download with progress. GitHub redirects asset downloads to a
/// signed storage URL that rejects a second credential, so the token is
/// dropped on redirect.
enum Download {
    static func file(_ request: URLRequest, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let delegate = DownloadDelegate(destination: file, progress: progress)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            delegate.continuation = continuation
            session.downloadTask(with: request).resume()
        }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let destination: URL
    let progress: @Sendable (Double) -> Void
    var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?

    init(destination: URL, progress: @escaping @Sendable (Double) -> Void) {
        self.destination = destination
        self.progress = progress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                    totalBytesWritten written: Int64, totalBytesExpectedToWrite expected: Int64) {
        if expected > 0 { progress(Double(written) / Double(expected)) }
    }

    /// The temp file is gone once this returns, so it's moved here.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            failure = UpdateError.http(http.statusCode)
            return
        }
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            failure = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error ?? failure { continuation?.resume(throwing: error) } else { continuation?.resume() }
        continuation = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var next = request
        next.setValue(nil, forHTTPHeaderField: "Authorization")
        completionHandler(next)
    }
}

/// Runs a tool to completion and returns what it printed.
enum Shell {
    @discardableResult
    static func run(_ tool: String, _ args: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError.toolFailed((tool as NSString).lastPathComponent)
        }
        return String(decoding: data, as: UTF8.self)
    }
}
