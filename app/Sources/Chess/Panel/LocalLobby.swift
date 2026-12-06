import SwiftUI

/// The Local page before a game: switch yourself visible, see who else on
/// this network has Chess open, challenge them (or answer them), connect by
/// address where the network hides people, and resume games left unfinished.
struct LocalLobby: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if state.lan.isVisible {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        YouRow()
                        if let problem = state.lan.problem {
                            Text(problem).font(Theme.ui(11.5)).foregroundStyle(Theme.fail)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        challenges
                        people
                        newGame
                        unfinished
                        section("CONNECT BY ADDRESS") { AddressField() }
                    }
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.never)
            } else {
                hidden
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .card(padding: 14)
    }

    private var header: some View {
        HStack {
            Text("Play on this network").font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text)
            Spacer()
            Switch(isOn: Binding(get: { state.lan.isVisible }, set: { state.setLanVisible($0) }))
                .help(state.lan.isVisible ? "Others on this network can see and challenge you" : "Hidden from this network")
        }
    }

    private var hidden: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Turn on to see who else on this Wi-Fi has Chess open, and to let them see you. macOS asks once to let Chess use the local network.")
                .font(Theme.ui(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Button { state.setLanVisible(true) } label: {
                Label("Be visible on this network", systemImage: "wifi").frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatButtonStyle(prominent: true))
            if !state.unfinishedLocalGames.isEmpty {
                Text("You have unfinished games: turn this on to pick them up.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.accentSoft)
            }
        }
    }

    @ViewBuilder private var challenges: some View {
        if let mine = state.outgoingChallenge {
            ChallengeRow(challenge: mine)
        }
        ForEach(state.incomingChallenges) { ChallengeRow(challenge: $0) }
    }

    private var people: some View {
        section("ON THIS NETWORK") {
            let people = state.lanPeople
            if people.isEmpty {
                Text("No one else yet. People show up here when they open Chess on this network and turn this on.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 2) {
                    ForEach(people, id: \.id) { PersonRow(person: $0) }
                }
            }
        }
    }

    private var newGame: some View {
        @Bindable var state = state
        return VStack(alignment: .leading, spacing: 12) {
            section("TIME") { ClockGrid(clocks: [.untimed] + MatchClock.presets, choice: $state.lanClock) }
            section("PLAY AS") { PlayColourRow(choice: $state.lanColour) }
        }
    }

    @ViewBuilder private var unfinished: some View {
        let games = state.unfinishedLocalGames
        if !games.isEmpty {
            section("UNFINISHED GAMES") {
                VStack(spacing: 2) {
                    ForEach(games) { UnfinishedRow(game: $0) }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.caps(10)).tracking(0.8).foregroundStyle(Theme.faint)
            content()
        }
    }
}
