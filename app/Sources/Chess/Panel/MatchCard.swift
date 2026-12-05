import SwiftUI

/// The bot game above the other cards: who you're playing, whose turn it is,
/// Resign while it runs, and the result with Rematch and New bot after.
struct MatchCard: View {
    @Environment(AppState.self) private var state
    let match: Match

    var body: some View {
        HStack(spacing: 10) {
            BotAvatar(bot: match.bot, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(match.bot.name).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text)
                    Text(String(match.bot.rating)).font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.dim)
                    Text("· \(match.clock.label)").font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.faint)
                }
                status
            }
            Spacer(minLength: 6)
            actions
        }
        .card(padding: 12)
    }

    @ViewBuilder private var status: some View {
        if let outcome = match.outcome {
            Text(outcome.summary).font(Theme.ui(11.5, .semibold)).foregroundStyle(Theme.accentSoft)
        } else if state.position?.whiteToMove == match.youPlayWhite {
            Text("Your move").font(Theme.ui(11.5)).foregroundStyle(Theme.good)
        } else {
            ThinkingLabel(name: match.bot.name)
        }
    }

    @ViewBuilder private var actions: some View {
        if match.isRunning {
            Button { state.resign() } label: { Label("Resign", systemImage: "flag.fill") }
                .labelStyle(.titleAndIcon).buttonStyle(FlatButtonStyle())
        } else {
            HStack(spacing: 6) {
                Button { state.reviewBotGame() } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(FlatButtonStyle()).help("Review the game from the first move")
                Button { state.rematch() } label: { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(FlatButtonStyle(prominent: true)).help("Rematch")
                Button { state.openBotPicker() } label: { Image(systemName: "person.2.fill") }
                    .buttonStyle(FlatButtonStyle()).help("Pick another bot")
            }
        }
    }
}

/// "Club is thinking" with dots that count up while it does.
private struct ThinkingLabel: View {
    let name: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.4)) { context in
            let dots = Int(context.date.timeIntervalSinceReferenceDate / 0.4) % 4
            Text("\(name) is thinking" + String(repeating: ".", count: dots))
                .font(Theme.ui(11.5)).foregroundStyle(Theme.dim)
        }
    }
}
