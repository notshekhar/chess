import SwiftUI

/// The import sheet's chess.com and Lichess tabs: a username, then that
/// player's games newest first (clicking one loads it, seen from that
/// player's side), or a game link, followed live if it's still being played.
struct OnlinePanel: View {
    @Environment(AppState.self) private var state
    @Bindable var browser: OnlineBrowser
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("\(browser.site.name) username, or paste a game link", text: $browser.username)
                    .textFieldStyle(.plain)
                    .font(Theme.ui(13))
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.well))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(focused ? Theme.accent : Theme.line))
                    .focused($focused)
                    .onSubmit(submit)
                Button(browser.isLink ? "Import game" : "Show games", action: submit)
                    .buttonStyle(FlatButtonStyle(prominent: true))
                    .disabled(browser.username.trimmingCharacters(in: .whitespaces).isEmpty || browser.loading)
            }
            list
                .frame(height: 300)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.well))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .onAppear { focused = browser.games.isEmpty }
    }

    /// A link imports that one game; a username lists their games.
    private func submit() {
        if browser.isLink {
            state.openLink(browser.link, from: browser)
        } else {
            browser.fetch()
        }
    }

    @ViewBuilder private var list: some View {
        if let error = browser.error, browser.games.isEmpty || browser.isLink {
            message(error, color: Theme.fail)
        } else if browser.games.isEmpty || browser.isLink {
            let idle = browser.isLink ? "Press Import game to load it. A game still being played is followed live." : "Type a username to see their recent games, or paste a game link like \(browser.site.linkHint)."
            message(browser.loading ? (browser.isLink ? "Finding the game…" : "Fetching games…") : idle, color: Theme.dim)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(browser.games) { game in
                        GameRow(game: game, browser: browser) {
                            state.load(game.pgn, fromBlack: browser.playedBlack(game))
                        }
                    }
                    footer
                }
                .padding(6)
            }
            .scrollIndicators(.never)
        }
    }

    @ViewBuilder private var footer: some View {
        if browser.loading {
            Text("Loading…").font(Theme.ui(11.5)).foregroundStyle(Theme.dim).frame(height: 34)
        } else if browser.hasMore {
            Button(browser.site.olderLabel) { browser.loadOlder() }.buttonStyle(FlatButtonStyle()).padding(.vertical, 6)
        }
    }

    private func message(_ text: String, color: Color) -> some View {
        Text(text).font(Theme.ui(12)).foregroundStyle(color).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
    }
}

/// One game: the result from the player's side, the opponent, the time
/// control and when it ended.
private struct GameRow: View {
    let game: ChessComGame
    let browser: OnlineBrowser
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        let black = browser.playedBlack(game)
        let me = black ? game.black : game.white
        let them = black ? game.white : game.black
        HStack(spacing: 10) {
            outcomeChip
            Circle().fill(black ? Color(hex: 0x3D354F) : .white).frame(width: 9, height: 9)
                .overlay(Circle().stroke(Theme.line))
                .help(black ? "Played black" : "Played white")
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("vs \(them.username)").font(Theme.ui(12.5, .medium)).foregroundStyle(Theme.text).lineLimit(1)
                    Text("\(them.rating)").font(Theme.ui(11.5)).foregroundStyle(Theme.dim)
                }
                Text("\(me.username) \(me.rating) · \(game.time_class.capitalized)").font(Theme.ui(11)).foregroundStyle(Theme.faint)
            }
            Spacer()
            Image(systemName: Self.symbol(game.time_class)).font(.system(size: 11)).foregroundStyle(Theme.dim)
            Text(game.ended, format: .relative(presentation: .named)).font(Theme.ui(11)).foregroundStyle(Theme.dim)
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? Theme.raised : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .pointerCursor()
    }

    private var outcomeChip: some View {
        let (text, color): (String, Color) = switch browser.outcome(game) {
        case .win: ("W", Color(hex: 0x0FCC71))
        case .loss: ("L", Theme.fail)
        case .draw: ("D", Theme.dim)
        }
        return Text(text).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(color))
    }

    static func symbol(_ timeClass: String) -> String {
        switch timeClass {
        case "bullet": "bolt.fill"
        case "blitz": "flame.fill"
        case "rapid": "timer"
        default: "sun.max.fill"
        }
    }
}
