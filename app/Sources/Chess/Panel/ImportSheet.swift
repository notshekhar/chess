import SwiftUI

/// Getting a game in: paste a PGN or FEN, or pick one of a chess.com
/// player's games. Floats over the window.
struct ImportSheet: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Import a game").font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Segmented(options: [(AppState.ImportTab.paste, "PASTE"), (.chessCom, "CHESS.COM"), (.lichess, "LICHESS"), (.saved, "SAVED")], value: $state.importTab)
                Button { close() } label: { Image(systemName: "xmark") }.buttonStyle(IconButtonStyle())
            }
            switch state.importTab {
            case .paste: PastePanel(close: close)
            case .chessCom: OnlinePanel(browser: state.chessCom)
            case .lichess: OnlinePanel(browser: state.lichess)
            case .saved: SavedPanel()
            }
            if let notice = state.notice {
                Text(notice).font(Theme.ui(11.5)).foregroundStyle(Theme.fail).lineLimit(3)
            }
        }
        .padding(18)
        .frame(width: 560)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
        .onAppear { state.notice = nil }
    }

    private func close() { state.showImport = false }
}

/// Paste a PGN (tags, moves and clocks are read) or a FEN.
private struct PastePanel: View {
    @Environment(AppState.self) private var state
    let close: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste a PGN (moves, tags and clocks are read) or a FEN to start from.")
                .font(Theme.ui(12)).foregroundStyle(Theme.dim)
            TextEditor(text: $text)
                .font(Theme.mono(11.5))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 260)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? Theme.accent : Theme.line))
                .focused($focused)
            HStack(spacing: 8) {
                Button("Open file…") { state.openGamePanel() }.buttonStyle(FlatButtonStyle())
                Button("New board") { state.newBoard(); close() }.buttonStyle(FlatButtonStyle())
                Spacer()
                Button("Cancel") { close() }.buttonStyle(FlatButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Load") { state.load(text) }.buttonStyle(FlatButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear { focused = true }
    }
}
