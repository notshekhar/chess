import Foundation
import Network

/// One connection to another Chess app, carrying LanMessages as JSON lines.
///
/// It pings while quiet and closes itself when nothing at all has arrived
/// for `silenceLimit`: a Mac that went to sleep or left the network never
/// says goodbye, and TCP alone can take minutes to notice.
@MainActor
final class LanLink {
    static let pingEvery: Duration = .seconds(3)
    static let silenceLimit: TimeInterval = 10

    /// The other app, once its hello has arrived.
    private(set) var peerID: String?
    private(set) var peerName: String?
    private(set) var peerVersion: Int?
    var onMessage: ((LanLink, LanMessage) -> Void)?
    var onClose: ((LanLink) -> Void)?

    private let connection: NWConnection
    private var buffer = LineBuffer()
    private var lastHeard = Date()
    private(set) var isClosed = false

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// The other end's address, for showing and for reconnecting by IP.
    var remoteHost: String? {
        guard case .hostPort(let host, _) = connection.currentPath?.remoteEndpoint ?? connection.endpoint else { return nil }
        return "\(host)".split(separator: "%").first.map(String.init)
    }

    func start(hello: LanMessage) {
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.changed(state) }
        }
        connection.start(queue: .main)
        send(hello)
        receive()
        keepAlive()
    }

    func send(_ message: LanMessage) {
        guard !isClosed else { return }
        connection.send(content: message.encodedLine(), completion: .contentProcessed { [weak self] error in
            guard error != nil else { return }
            MainActor.assumeIsolated { self?.close() }
        })
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
        onClose?(self)
    }

    private func changed(_ state: NWConnection.State) {
        switch state {
        // Waiting is a refused or unreachable address: the caller tries again later.
        case .failed, .cancelled, .waiting: close()
        default: break
        }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated { self?.received(data, isComplete: isComplete || error != nil) }
        }
    }

    private func received(_ data: Data?, isComplete: Bool) {
        guard !isClosed else { return }
        if let data, !data.isEmpty {
            lastHeard = Date()
            guard let lines = buffer.append(data) else { return close() }
            for line in lines {
                guard let message = try? JSONDecoder().decode(LanMessage.self, from: line) else { continue }
                handle(message)
                if isClosed { return }
            }
        }
        if isComplete { return close() }
        receive()
    }

    private func handle(_ message: LanMessage) {
        switch message {
        case .ping: return
        case .hello(let id, let name, let version):
            peerID = id
            peerName = name
            peerVersion = version
        default: break
        }
        onMessage?(self, message)
    }

    private func keepAlive() {
        Task { [weak self] in
            while let link = self, !link.isClosed {
                if Date().timeIntervalSince(link.lastHeard) > Self.silenceLimit { return link.close() }
                link.send(.ping)
                try? await Task.sleep(for: Self.pingEvery)
            }
        }
    }
}
