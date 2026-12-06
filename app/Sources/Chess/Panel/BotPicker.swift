import SwiftUI

/// Picking a game against a bot, in place of the cards beside the board:
/// every bot with its rating, the clock, your colour, then Play.
struct BotPicker: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if state.bots.isEmpty {
                Text(state.engineProblem ?? "Starting the engine…")
                    .font(Theme.ui(12)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                botList
                section("TIME") { clockGrid }
                section("PLAY AS") { colourRow }
                playButton
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .card(padding: 14)
    }

    private var header: some View {
        HStack {
            Text("Play a bot").font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text)
            Spacer()
        }
    }

    private var botList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(state.bots) { bot in
                        BotRow(bot: bot, selected: bot.id == state.chosenBot?.id)
                            .id(bot.id)
                            .onTapGesture { state.botChoice = bot.id }
                    }
                }
            }
            .scrollIndicators(.never)
            .onAppear { proxy.scrollTo(state.chosenBot?.id, anchor: .center) }
        }
    }

    private var clockGrid: some View {
        @Bindable var state = state
        return ClockGrid(clocks: MatchClock.presets, choice: $state.clockChoice)
    }

    private var colourRow: some View {
        @Bindable var state = state
        return PlayColourRow(choice: $state.colourChoice)
    }

    private var playButton: some View {
        Button { state.startMatch() } label: {
            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                Text(state.chosenBot.map { "Play \($0.name)" } ?? "Play")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(FlatButtonStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.caps(10)).tracking(0.8).foregroundStyle(Theme.faint)
            content()
        }
    }
}

/// One bot: its mark, name, a line about how it plays, and its rating.
private struct BotRow: View {
    let bot: BotLevel
    let selected: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            BotAvatar(bot: bot, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(bot.name).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text)
                Text(bot.blurb).font(Theme.ui(10.5)).foregroundStyle(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(String(bot.rating))
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(selected ? Theme.chipText : Theme.text)
                .padding(.horizontal, 7).frame(height: 20)
                .background(Capsule().fill(selected ? Theme.chip : Theme.raised))
        }
        .padding(.horizontal, 8).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Theme.raised : hovering ? Theme.well : .clear))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(selected ? Theme.accent : .clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}

/// A bot's mark: its initial on a colour that warms as the rating climbs.
struct BotAvatar: View {
    let bot: BotLevel
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(tier)
            .overlay(Text(String(bot.name.prefix(1))).font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.chipText))
            .frame(width: size, height: size)
    }

    private var tier: Color {
        switch bot.rating {
        case ..<800: Color(hex: 0x8FE3B0)
        case ..<1400: Theme.accentSoft
        case ..<2000: Color(hex: 0x66E0DF)
        case ..<2600: Color(hex: 0xEFBB88)
        default: Color(hex: 0xFF937F)
        }
    }
}
