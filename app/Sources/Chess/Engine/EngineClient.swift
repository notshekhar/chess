import Foundation

/// Talks to chess-engine over its stdin/stdout, one JSON object per line.
/// The engine is Chess's child: when Chess quits, its stdin closes and it
/// exits, taking Stockfish with it.
@MainActor
final class EngineClient {
    enum Failure: Error, LocalizedError {
        case notRunning, engine(String)
        var errorDescription: String? {
            switch self {
            case .notRunning: "The chess engine isn't running."
            case .engine(let message): message
            }
        }
    }

    /// Pushed events by name ("analysis", "reviewMove", …) with their raw data.
    var onEvent: ((String, Data) -> Void)?

    private var process: Process?
    private var input: FileHandle?
    private var nextID = 0
    private var waiting: [Int: CheckedContinuation<Data, Error>] = [:]
    private var buffer = Data()

    /// Starts the engine binary; false when it can't be found or launched.
    func start() -> Bool {
        guard let url = Self.locate() else { return false }
        let process = Process()
        process.executableURL = url
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.standardError
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            Task { @MainActor in self?.receive(chunk) }
        }
        do { try process.run() } catch { return false }
        self.process = process
        input = stdin.fileHandleForWriting
        return true
    }

    func stop() {
        try? input?.close()
        input = nil
        process?.waitUntilExit()
        process = nil
    }

    func call<Result: Decodable>(_ method: String, _ params: [String: Any] = [:], as: Result.Type = Result.self) async throws -> Result {
        let data = try await send(method, params)
        return try JSONDecoder().decode(Result.self, from: data)
    }

    /// For methods whose answer carries nothing.
    func fire(_ method: String, _ params: [String: Any] = [:]) {
        Task { _ = try? await send(method, params) }
    }

    private func send(_ method: String, _ params: [String: Any]) async throws -> Data {
        guard let input else { throw Failure.notRunning }
        nextID += 1
        let id = nextID
        var line = try JSONSerialization.data(withJSONObject: ["id": id, "method": method, "params": params])
        line.append(0x0a)
        return try await withCheckedThrowingContinuation { continuation in
            waiting[id] = continuation
            do { try input.write(contentsOf: line) } catch {
                waiting[id] = nil
                continuation.resume(throwing: error)
            }
        }
    }

    private func receive(_ chunk: Data) {
        if chunk.isEmpty { return failAll() }
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: 0x0a) {
            let line = buffer[buffer.startIndex..<newline]
            buffer = Data(buffer[buffer.index(after: newline)...])
            handle(line)
        }
    }

    private func handle(_ line: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return }
        if let name = object["event"] as? String {
            let data = (try? JSONSerialization.data(withJSONObject: object["data"] ?? [:])) ?? Data()
            onEvent?(name, data)
            return
        }
        guard let id = object["id"] as? Int, let continuation = waiting.removeValue(forKey: id) else { return }
        if let message = object["error"] as? String {
            continuation.resume(throwing: Failure.engine(message))
        } else {
            let result = (try? JSONSerialization.data(withJSONObject: object["result"] ?? [:], options: .fragmentsAllowed)) ?? Data()
            continuation.resume(returning: result)
        }
    }

    private func failAll() {
        for continuation in waiting.values { continuation.resume(throwing: Failure.notRunning) }
        waiting.removeAll()
    }

    /// The bundled engine in the app, or a dev build: $CHESS_ENGINE, then
    /// bin/chess-engine in or above the working directory.
    private static func locate() -> URL? {
        let env = ProcessInfo.processInfo.environment["CHESS_ENGINE"].map { URL(fileURLWithPath: $0) }
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("chess-engine")
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let dev = [cwd, cwd.deletingLastPathComponent()].map { $0.appendingPathComponent("bin/chess-engine") }
        return ([env, bundled] + dev).compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
