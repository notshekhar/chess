import SwiftUI

/// The games tab: a box to paste any game or link into, a new game, and
/// every game under All / Saved / Bots, live ones marked with their unseen
/// moves. Opening a game puts it on this app's board, not the window's.
struct MenuGamesTab: View {
    @Environment(AppState.self) private var state
    @AppStorage("menuGameScope") private var scope = GameScope.all
    let opened: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                QuickPasteBox(loaded: opened)
                Button {
                    state.newBoard()
                    opened()
                } label: { Image(systemName: "plus") }
                    .buttonStyle(RoundButtonStyle(size: 32)).help("New game")
            }
            scopes
            list
        }
    }

    private var scopes: some View {
        HStack(spacing: 4) {
            ForEach(GameScope.allCases, id: \.self) { item in
                ScopeChip(title: item.shortTitle, count: state.games(in: item).count, chosen: scope == item) {
                    withAnimation(Theme.snap) { scope = item }
                }
            }
            Spacer(minLength: 0)
            if state.liveGameCount > 0 {
                HStack(spacing: 5) {
                    LiveDot(size: 6)
                    Text("\(state.liveGameCount) live").font(Theme.ui(11, .semibold)).foregroundStyle(Theme.fail)
                }
                .help("Games still being played, kept in sync in the background")
            }
        }
    }

    @ViewBuilder private var list: some View {
        let games = state.games(in: scope)
        if games.isEmpty {
            Text(scope.empty).font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 6)
        } else {
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(games) { ListedGameItem(game: $0, opened: opened) }
                }
            }
            .scrollIndicators(.never)
            .frame(maxHeight: .infinity)
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well))
        }
    }
}

private extension GameScope {
    var shortTitle: String {
        switch self {
        case .all: "All"
        case .saved: "Saved"
        case .bots: "Bots"
        case .local: "Local"
        }
    }
}

/// One scope as a small capsule with its count; the chosen one is filled.
private struct ScopeChip: View {
    let title: String
    let count: Int
    let chosen: Bool
    let choose: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 5) {
                Text(title).font(Theme.ui(11.5, .semibold))
                Text(String(count)).font(Theme.ui(10.5, .medium).monospacedDigit())
                    .foregroundStyle(chosen ? Theme.chipText.opacity(0.55) : Theme.faint)
            }
            .foregroundStyle(chosen ? Theme.chipText : hovering ? Theme.text : Theme.dim)
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(chosen ? Theme.chip : hovering ? Theme.raised : Theme.card))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}

/// One box for any game: type or paste a PGN, FEN, or a chess.com or
/// Lichess link and press Return; the clipboard button loads what's copied.
private struct QuickPasteBox: View {
    @Environment(AppState.self) private var state
    let loaded: () -> Void
    @State private var text = ""

    var body: some View {
        HStack(spacing: 6) {
            TextField("Paste a PGN, FEN or game link", text: $text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .onSubmit(load)
            Button {
                state.pasteGame()
                loaded()
            } label: { Image(systemName: "doc.on.clipboard") }
                .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Load from the clipboard")
            Button(action: load) { Image(systemName: "return") }
                .buttonStyle(.plain).foregroundStyle(isEmpty ? Theme.faint : Theme.text)
                .disabled(isEmpty).help("Load")
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.line))
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func load() {
        guard !isEmpty else { return }
        state.quickLoad(text)
        text = ""
        loaded()
    }
}
