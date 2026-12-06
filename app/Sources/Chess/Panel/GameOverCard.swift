import SwiftUI

/// Over the board when a game ends: how it ended, and the way on — review
/// it move by move, play again, or pick another bot or person.
struct GameOverCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let match = state.match, let outcome = match.outcome, !match.cardDismissed {
            GameOverCardBody(match: match, outcome: outcome).id(match.id)
        }
    }
}

private struct GameOverCardBody: View {
    @Environment(AppState.self) private var state
    let match: Match
    let outcome: Match.Outcome
    @State private var shown = false

    private enum Result { case won, lost, drew }

    private var result: Result {
        if outcome.result == "1/2-1/2" { return .drew }
        return (outcome.result == "1-0") == match.youPlayWhite ? .won : .lost
    }

    var body: some View {
        VStack(spacing: 10) {
            badge
            Text(outcome.summary).font(Theme.ui(19, .bold)).foregroundStyle(Theme.text)
            Text(subtitle)
                .font(Theme.ui(12.5, .medium).monospacedDigit()).foregroundStyle(Theme.dim)
            Button { state.reviewInGames() } label: {
                Label("Review game", systemImage: "magnifyingglass").frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatButtonStyle(prominent: true))
            .padding(.top, 4)
            HStack(spacing: 6) {
                Button { state.rematch() } label: { Label("Rematch", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                if match.bot != nil {
                    Button { state.openBotPicker() } label: { Label("New bot", systemImage: "person.2.fill").frame(maxWidth: .infinity) }
                } else {
                    Button { state.closeLocalGame() } label: { Label("People", systemImage: "wifi").frame(maxWidth: .infinity) }
                }
            }
            .buttonStyle(FlatButtonStyle())
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 16)
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
        .overlay(alignment: .topTrailing) {
            Button { state.dismissGameOverCard() } label: { Image(systemName: "xmark") }
                .buttonStyle(IconButtonStyle()).help("Close, to look at the board")
                .padding(8)
        }
        .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        .scaleEffect(shown ? 1 : 0.92)
        .opacity(shown ? 1 : 0)
        .task {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78).delay(delay)) { shown = true }
        }
    }

    private var subtitle: String {
        let rating = match.bot.map { " \($0.rating)" } ?? ""
        return "vs \(match.opponent.name)\(rating) · \(match.clock.label)"
    }

    /// A beat after the last move lands, so the final position is seen
    /// first; after a mate, once its stamp and the confetti have had their moment.
    private var delay: Double {
        let stamped = outcome.termination.contains("checkmate") || outcome.result == "1/2-1/2"
        return stamped ? BrilliantCelebration.touchdown + 1.9 : 0.5
    }

    private var badge: some View {
        let (symbol, tint): (String, Color) = switch result {
        case .won: ("trophy.fill", Color(hex: 0x14B866))
        case .lost: ("flag.fill", Theme.fail)
        case .drew: ("equal", Theme.dim)
        }
        return Image(systemName: symbol)
            .font(.system(size: 22, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(Circle().fill(tint))
            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 3))
            .shadow(color: tint.opacity(0.55), radius: 14)
    }
}
