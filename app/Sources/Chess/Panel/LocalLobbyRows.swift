import SwiftUI

/// You on this network: your name (click to change it) and the address
/// others reach you at.
struct YouRow: View {
    @Environment(AppState.self) private var state
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            PersonAvatar(name: state.lan.myName, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                if editing {
                    TextField("Your name", text: $draft)
                        .textFieldStyle(.plain).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text)
                        .focused($focused)
                        .onSubmit(save)
                        .onExitCommand { editing = false }
                } else {
                    Text(state.lan.myName).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        .onTapGesture(perform: edit).help("Click to change your name")
                }
                HStack(spacing: 5) {
                    Circle().fill(Theme.good).frame(width: 6, height: 6)
                    Text(address).font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.dim).textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
            Text("YOU").font(Theme.caps(9.5)).tracking(0.8).foregroundStyle(Theme.faint)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well))
    }

    private var address: String {
        let ip = LocalAddress.current() ?? "no network"
        guard let port = state.lan.port, port != LanNetwork.preferredPort else { return "Visible · \(ip)" }
        return "Visible · \(ip):\(port)"
    }

    private func edit() {
        draft = state.lan.myName
        editing = true
        focused = true
    }

    private func save() {
        state.renameOnLan(draft)
        editing = false
    }
}

/// Someone else here: their name, address and whether they can play, and Challenge.
struct PersonRow: View {
    @Environment(AppState.self) private var state
    let person: LanPerson
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            PersonAvatar(name: person.name, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(person.name).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(detail).font(Theme.ui(10.5).monospacedDigit()).foregroundStyle(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { state.challenge(person) } label: { Text(button) }
                .buttonStyle(FlatButtonStyle(prominent: canChallenge))
                .disabled(!canChallenge)
        }
        .padding(.horizontal, 8).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(hovering ? Theme.well : .clear))
        .onHover { hovering = $0 }
    }

    private var peer: LanNetwork.Peer? { state.lan.peers.first { $0.id == person.id } }
    private var outdated: Bool { (state.lan.version(of: person.id) ?? LanMessage.version) != LanMessage.version }
    private var busy: Bool { peer?.busy == true }

    private var canChallenge: Bool {
        !outdated && !busy && state.outgoingChallenge == nil && !state.localGameRunning
    }

    private var button: String {
        if outdated { return "Update" }
        if busy { return "Busy" }
        return state.outgoingChallenge?.person.id == person.id ? "Sent" : "Challenge"
    }

    private var detail: String {
        let address = state.lan.address(of: person.id) ?? "connected"
        if outdated { return "\(address) · needs an update" }
        return busy ? "\(address) · in a game" : address
    }
}

/// A challenge waiting for an answer: yours (Cancel) or theirs (Accept, Decline),
/// with the time it has left.
struct ChallengeRow: View {
    @Environment(AppState.self) private var state
    let challenge: LanChallenge

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                PersonAvatar(name: challenge.person.name, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Text("\(challenge.clock.label) · you play \(challenge.youPlayWhite ? "white" : "black")")
                        .font(Theme.ui(11)).foregroundStyle(Theme.dim)
                }
                Spacer(minLength: 0)
                Countdown(until: challenge.sent.addingTimeInterval(LanChallenge.lifetime))
            }
            HStack(spacing: 6) {
                if challenge.fromMe {
                    Button { state.cancelChallenge(challenge) } label: { Text("Cancel").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle())
                } else {
                    Button { state.acceptChallenge(challenge) } label: { Label("Accept", systemImage: "checkmark").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle(prominent: true))
                    Button { state.declineChallenge(challenge) } label: { Text("Decline").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle())
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(challenge.fromMe ? Theme.line : Theme.accent, lineWidth: 1))
    }

    private var title: String {
        challenge.fromMe ? "Waiting for \(challenge.person.name)…" : "\(challenge.person.name) challenges you"
    }
}

/// Seconds left on a challenge.
private struct Countdown: View {
    let until: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text("\(max(0, Int(until.timeIntervalSince(context.date).rounded(.up))))s")
                .font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
        }
    }
}

/// A game left unfinished: who, how far, whether they're here now, and Resume.
struct UnfinishedRow: View {
    @Environment(AppState.self) private var state
    let game: AppState.UnfinishedLocalGame

    var body: some View {
        HStack(spacing: 10) {
            PersonAvatar(name: game.record.opponent.name, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("vs \(game.record.opponent.name)").font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(detail).font(Theme.ui(10.5)).foregroundStyle(here ? Theme.good : Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { state.resumeLocalGame(game) } label: { Text("Resume") }
                .buttonStyle(FlatButtonStyle(prominent: here))
                .disabled(state.localGameRunning)
        }
        .padding(.horizontal, 8).frame(height: 46)
    }

    private var here: Bool { state.lan.isConnected(game.record.opponent.id) || state.lan.peers.contains { $0.id == game.record.opponent.id } }

    private var detail: String {
        let moves = "\(game.row.moves) moves · \(game.record.clock.label)"
        return here ? "\(moves) · here now" : moves
    }
}

/// An address typed in, for networks that hide people from each other.
struct AddressField: View {
    @Environment(AppState.self) private var state
    @State private var address = ""

    var body: some View {
        HStack(spacing: 6) {
            TextField("192.168.1.23", text: $address)
                .textFieldStyle(.plain).font(Theme.ui(12).monospacedDigit()).foregroundStyle(Theme.text)
                .padding(.horizontal, 9).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.well))
                .onSubmit(connect)
            Button(action: connect) { Text("Connect") }
                .buttonStyle(FlatButtonStyle())
                .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func connect() {
        let parts = address.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard let host = parts.first else { return }
        state.lan.connect(host: String(host), port: parts.count > 1 ? UInt16(parts[1]) ?? LanNetwork.preferredPort : LanNetwork.preferredPort)
        address = ""
    }
}
