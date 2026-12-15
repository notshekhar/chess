import SwiftUI

/// The match card's buttons. While the game runs: answering a draw offered
/// to you, or Abort, Offer draw, Claim win, give them time and Resign as
/// they apply. After:
/// Review, Rematch, and back to picking a bot or a person.
struct MatchActions: View {
    @Environment(AppState.self) private var state
    let match: Match

    var body: some View {
        if match.isRunning {
            if match.bot == nil, state.localSession?.drawOffer == .byThem {
                drawAnswer
            } else {
                running
            }
        } else {
            finished
        }
    }

    private var drawAnswer: some View {
        HStack(spacing: 6) {
            Button { state.answerDraw(accept: true) } label: { Label("Accept draw", systemImage: "equal").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(prominent: true))
            Button { state.answerDraw(accept: false) } label: { Label("Decline", systemImage: "xmark").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle())
        }
    }

    private var running: some View {
        HStack(spacing: 6) {
            if match.bot != nil {
                Button { state.offerDrawToBot() } label: { Label("Draw", systemImage: "equal") }
                    .buttonStyle(FlatButtonStyle())
                    .disabled(match.drawOfferedAt == match.tip)
                    .help("Offer \(match.opponent.name) a draw: it takes one only when the position is level (0.0)")
            } else {
                if state.canAbortLocalGame {
                    Button { state.abortLocalGame() } label: { Label("Abort", systemImage: "xmark.circle") }
                        .buttonStyle(FlatButtonStyle()).help("End the game with no result")
                }
                if state.localSession?.canClaim() == true {
                    Button { state.claimLocalWin() } label: { Label("Claim win", systemImage: "trophy") }
                        .buttonStyle(FlatButtonStyle()).help("\(match.opponent.name) left and hasn't come back")
                } else if state.localSession?.split != true {
                    Button { state.offerDraw() } label: { Label("Draw", systemImage: "equal") }
                        .buttonStyle(FlatButtonStyle())
                        .disabled(state.localSession?.drawOffer != nil || state.localSession?.present != true)
                        .help("Offer a draw; a move from them declines it")
                }
                if match.clock.isTimed, state.localSession?.split != true { GiveTimeButton() }
            }
            Spacer(minLength: 0)
            if match.bot != nil || state.localSession?.split != true { ResignButton() }
        }
        .labelStyle(.titleAndIcon)
    }

    private var finished: some View {
        HStack(spacing: 6) {
            Button { state.reviewInGames() } label: { Label("Review", systemImage: "magnifyingglass").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(prominent: true))
            Button { state.rematch() } label: { Label("Rematch", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle())
                .disabled(match.bot == nil && state.outgoingChallenge != nil)
            if match.bot != nil {
                Button { state.openBotPicker() } label: { Image(systemName: "person.2.fill") }
                    .buttonStyle(FlatButtonStyle()).help("Pick another bot")
            } else {
                Button { state.closeLocalGame() } label: { Image(systemName: "wifi") }
                    .buttonStyle(FlatButtonStyle()).help("Back to the people on this network")
            }
        }
    }
}

/// Resign, asked twice: the first press turns it into "Resign?", which
/// resigns; it turns back by itself after a few seconds.
private struct ResignButton: View {
    @Environment(AppState.self) private var state
    @State private var asking = false

    var body: some View {
        Button {
            if asking { state.resign() } else { ask() }
        } label: {
            Label(asking ? "Resign?" : "Resign", systemImage: "flag.fill")
        }
        .buttonStyle(FlatButtonStyle(prominent: asking))
        .labelStyle(.titleAndIcon)
        .help(asking ? "Press again to resign" : "Resign the game")
    }

    private func ask() {
        withAnimation(Theme.snap) { asking = true }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(Theme.snap) { asking = false }
        }
    }
}
