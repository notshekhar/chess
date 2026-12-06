import Foundation
import Network

/// Chess on this network: makes this Mac findable (Bonjour), finds the other
/// Macs running Chess, and keeps the links to them. It knows nothing about
/// games: AppState+Lan reads what arrives and says what to send.
@Observable
@MainActor
final class LanNetwork {
    /// The Bonjour type both apps advertise and browse (Info.plist lists it).
    static let serviceType = "_chessboard._tcp"
    /// The port asked for, so "Connect by IP" needs only an address; any
    /// free port is used if another app holds it.
    nonisolated static let preferredPort: UInt16 = 47_123

    /// Another Chess found on the network.
    struct Peer: Identifiable, Equatable {
        let id: String
        let name: String
        let address: String?
        let version: Int
        let busy: Bool
        let endpoint: NWEndpoint
    }

    let myID: String
    var myName: String {
        didSet { if myName != oldValue { settingsChanged() } }
    }
    /// Others advertising on the network, by name.
    private(set) var peers: [Peer] = []
    /// Ids of the apps a link is open to, found or connected by address.
    private(set) var connected: Set<String> = []
    /// Names and versions heard in hellos, for apps not found by Bonjour.
    private(set) var heard: [String: (name: String, version: Int, address: String?)] = [:]
    private(set) var isVisible = false
    private(set) var port: UInt16?
    /// Why the network isn't working, in words for the page.
    private(set) var problem: String?
    /// Whether this app is in a game (others see "in a game").
    var busy = false {
        didSet { if busy != oldValue { advertise() } }
    }

    @ObservationIgnored var onMessage: ((String, LanMessage) -> Void)?
    @ObservationIgnored var onLinkChange: ((String, Bool) -> Void)?

    @ObservationIgnored private let discovery: Bool
    @ObservationIgnored private let askedPort: UInt16
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var links: [String: [LanLink]] = [:]
    @ObservationIgnored private var unnamed: [LanLink] = []

    /// `discovery` off listens and connects by address only (the self-check
    /// runs two on loopback without asking macOS for network access).
    init(id: String, name: String, port: UInt16 = LanNetwork.preferredPort, discovery: Bool = true) {
        myID = id
        myName = name
        askedPort = port
        self.discovery = discovery
    }

    func setVisible(_ on: Bool) {
        guard on != isVisible else { return }
        isVisible = on
        on ? start() : stop()
    }

    // MARK: Links

    func isConnected(_ id: String) -> Bool { connected.contains(id) }

    /// Sends to the app with this id; false if no link is open to it.
    @discardableResult
    func send(_ message: LanMessage, to id: String) -> Bool {
        guard let link = links[id]?.last(where: { !$0.isClosed }) else { return false }
        link.send(message)
        return true
    }

    /// Opens a link to an app found on the network (if none is open yet).
    func connect(to peer: Peer) {
        guard isVisible, !isConnected(peer.id) else { return }
        open(NWConnection(to: peer.endpoint, using: .tcp))
    }

    /// Opens a link to an address typed in, or remembered from a game.
    func connect(host: String, port: UInt16 = LanNetwork.preferredPort) {
        guard isVisible, let port = NWEndpoint.Port(rawValue: port), !host.isEmpty else { return }
        open(NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp))
    }

    /// Reaches an app by id: through Bonjour if it's been found, else at the
    /// address it last had.
    func reach(_ id: String, lastAddress: String?) {
        guard isVisible, !isConnected(id) else { return }
        if let peer = peers.first(where: { $0.id == id }) {
            connect(to: peer)
        } else if let lastAddress {
            let parts = lastAddress.split(separator: ":")
            connect(host: String(parts[0]), port: parts.count > 1 ? UInt16(parts[1]) ?? Self.preferredPort : Self.preferredPort)
        }
    }

    /// Where an app can be reached: its advertised or last-seen address and port.
    func address(of id: String) -> String? {
        if let peer = peers.first(where: { $0.id == id }), let address = peer.address { return address }
        return heard[id]?.address
    }

    func name(of id: String) -> String? {
        peers.first { $0.id == id }?.name ?? heard[id]?.name
    }

    func version(of id: String) -> Int? {
        heard[id]?.version ?? peers.first { $0.id == id }?.version
    }

    private var hello: LanMessage { .hello(id: myID, name: myName, version: LanMessage.version) }

    private func open(_ connection: NWConnection) {
        let link = LanLink(connection)
        adopt(link)
        link.start(hello: hello)
    }

    private func adopt(_ link: LanLink) {
        unnamed.append(link)
        link.onMessage = { [weak self] link, message in self?.received(message, on: link) }
        link.onClose = { [weak self] link in self?.closed(link) }
    }

    private func received(_ message: LanMessage, on link: LanLink) {
        if case .hello(let id, let name, let version) = message {
            guard id != myID else { return link.close() }
            unnamed.removeAll { $0 === link }
            links[id, default: []].append(link)
            heard[id] = (name, version, link.remoteHost)
            if connected.insert(id).inserted { onLinkChange?(id, true) }
            return
        }
        guard let id = link.peerID else { return }
        onMessage?(id, message)
    }

    /// Two apps can open links to each other at once; both are kept, and
    /// the app counts as gone only when its last link closes.
    private func closed(_ link: LanLink) {
        unnamed.removeAll { $0 === link }
        guard let id = link.peerID else { return }
        links[id]?.removeAll { $0 === link }
        if links[id]?.isEmpty ?? true {
            links[id] = nil
            if connected.remove(id) != nil { onLinkChange?(id, false) }
        }
    }

    // MARK: Listening and finding

    private func start() {
        problem = nil
        startListening()
        if discovery { startBrowsing() }
    }

    private func stop() {
        listener?.cancel()
        browser?.cancel()
        listener = nil
        browser = nil
        port = nil
        peers = []
        (links.values.flatMap { $0 } + unnamed).forEach { $0.close() }
    }

    private func startListening() {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let wanted = NWEndpoint.Port(rawValue: askedPort) ?? .any
        guard let listener = (try? NWListener(using: parameters, on: wanted)) ?? (try? NWListener(using: parameters, on: .any)) else {
            problem = "Couldn't listen on this network."
            return
        }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated {
                guard let self else { return connection.cancel() }
                let link = LanLink(connection)
                self.adopt(link)
                link.start(hello: self.hello)
            }
        }
        listener.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.listenerChanged(state) }
        }
        listener.start(queue: .main)
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            port = listener?.port?.rawValue
            advertise()
        case .failed(let error):
            problem = "Couldn't listen on this network: \(error.localizedDescription)"
        default: break
        }
    }

    /// Puts (or updates) this app on the network, with what others list: name, address, version, busy.
    private func advertise() {
        guard discovery, let listener, let port else { return }
        let txt = NWTXTRecord([
            "id": myID, "name": myName, "v": String(LanMessage.version), "busy": busy ? "1" : "0",
            "ip": LocalAddress.current().map { "\($0):\(port)" } ?? "",
        ])
        listener.service = NWListener.Service(name: "Chess \(myID.prefix(8))", type: Self.serviceType, txtRecord: txt)
    }

    private func startBrowsing() {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .tcp)
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.found(results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                if case .failed(let error) = state { self?.problem = Self.words(for: error) }
                if case .waiting(let error) = state { self?.problem = Self.words(for: error) }
            }
        }
        browser.start(queue: .main)
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        peers = results.compactMap { result -> Peer? in
            guard case .bonjour(let txt) = result.metadata, let id = txt["id"], id != myID else { return nil }
            return Peer(id: id, name: txt["name"] ?? "Chess", address: txt["ip"].flatMap { $0.isEmpty ? nil : $0 },
                        version: Int(txt["v"] ?? "") ?? 0, busy: txt["busy"] == "1", endpoint: result.endpoint)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if !peers.isEmpty { problem = nil }
    }

    private func settingsChanged() {
        advertise()
    }

    /// A browse that's refused is macOS's Local Network switch, off for Chess.
    private static func words(for error: NWError) -> String {
        if case .dns(let code) = error, code == -65570 {
            return "Chess isn't allowed on the local network. Turn it on in System Settings › Privacy & Security › Local Network."
        }
        return "Can't look for others on this network: \(error.localizedDescription)"
    }
}

/// This Mac's address on the local network (Wi-Fi or Ethernet), as others reach it.
enum LocalAddress {
    static func current() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let start = first else { return nil }
        defer { freeifaddrs(first) }
        var candidates: [(name: String, address: String)] = []
        for pointer in sequence(first: start, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  entry.ifa_flags & UInt32(IFF_UP) != 0, entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            candidates.append((String(cString: entry.ifa_name), String(cString: host)))
        }
        // Wi-Fi and Ethernet are en0, en1…; VPNs and bridges come after.
        return (candidates.first { $0.name.hasPrefix("en") } ?? candidates.first)?.address
    }
}
