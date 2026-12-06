import SwiftUI

/// The game above the other cards: who you're playing, where the game
/// stands, and what you can do (MatchActions): Resign while it runs (and for
/// a person, a draw, Abort and claiming a game they left), the result with
/// Review and Rematch after.
struct MatchCard: View {
    @Environment(AppState.self) private var state
    let match: Match

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                avatar
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(match.opponent.name).font(Theme.ui(13, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        if let bot = match.bot {
                            Text(String(bot.rating)).font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.dim)
                        }
                        Text("· \(match.clock.label)").font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.faint)
                    }
                    MatchStatus(match: match)
                }
                Spacer(minLength: 6)
            }
            MatchActions(match: match)
        }
        .card(padding: 12)
    }

    @ViewBuilder private var avatar: some View {
        switch match.opponent {
        case .bot(let bot): BotAvatar(bot: bot, size: 34)
        case .person(let person):
            PersonAvatar(name: person.name, size: 34)
                .overlay(alignment: .bottomTrailing) {
                    if match.isRunning { PresenceDot(present: state.localSession?.present == true) }
                }
        }
    }
}

/// One line on where the game stands.
private struct MatchStatus: View {
    @Environment(AppState.self) private var state
    let match: Match

    var body: some View {
        let (text, tint) = line
        if text.isEmpty {
            ThinkingLabel(name: match.opponent.name)
        } else {
            Text(text).font(Theme.ui(11.5, .medium)).foregroundStyle(tint).lineLimit(1)
        }
    }

    private var line: (String, Color) {
        if let outcome = match.outcome { return (outcome.summary, Theme.accentSoft) }
        if let session = state.localSession {
            if session.split { return ("The games don't match", Theme.fail) }
            if !session.present { return ("Waiting for \(match.opponent.name)…", Theme.dim) }
            if session.drawOffer == .byThem { return ("Offers a draw", Theme.accentSoft) }
            if session.drawOffer == .byYou { return ("Draw offered", Theme.dim) }
            return state.yourTurn ? ("Your move", Theme.good) : ("\(match.opponent.name) to move", Theme.dim)
        }
        return state.yourTurn ? ("Your move", Theme.good) : ("", Theme.dim)
    }
}

/// Green while the other player is on the game, grey while they're away.
private struct PresenceDot: View {
    let present: Bool

    var body: some View {
        Circle()
            .fill(present ? Theme.good : Theme.faint)
            .frame(width: 10, height: 10)
            .overlay(Circle().stroke(Theme.card, lineWidth: 2))
            .help(present ? "Connected" : "Away: both clocks are stopped")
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
