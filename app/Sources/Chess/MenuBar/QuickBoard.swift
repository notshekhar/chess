import SwiftUI

/// The menu bar's quick-analysis panel: the same game as the window, on a
/// smaller board with both clocks, the engine's view, a box to paste a PGN,
/// FEN or chess.com link into, New game and Save. Closing the window leaves this running.
struct QuickBoard: View {
    @Environment(AppState.self) private var state
    @State private var text = ""
    static let boardSize: CGFloat = 320

    var body: some View {
        VStack(spacing: 10) {
            header
            player(white: state.flipped)
            HStack(spacing: 8) {
                BoardView(size: Self.boardSize)
                EvalBar(height: Self.boardSize)
            }
            player(white: !state.flipped)
            controls
            importRow
            footer
        }
        .padding(14)
        .frame(width: Self.boardSize + EvalBar.width + 8 + 28)
        .background(Theme.page)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(state.shownLines.lines.first?.score.label ?? "…")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.chipText)
                .frame(width: 46, height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.chip))
            VStack(alignment: .leading, spacing: 1) {
                Text(state.tags.isEmpty ? "Analysis board" : "\(state.whiteName) vs \(state.blackName)")
                    .font(Theme.ui(12, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(state.liveLines.first?.san.prefix(6).joined(separator: " ") ?? (state.engineName ?? "Starting engine…"))
                    .font(Theme.ui(11)).foregroundStyle(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            Button { state.first() } label: { Image(systemName: "backward.end.fill") }.buttonStyle(RoundButtonStyle(size: 30))
            Button { state.back() } label: { Image(systemName: "chevron.left") }.buttonStyle(RoundButtonStyle(size: 30))
            Button { state.forward() } label: { Image(systemName: "chevron.right") }.buttonStyle(RoundButtonStyle(size: 30))
            Button { state.last() } label: { Image(systemName: "forward.end.fill") }.buttonStyle(RoundButtonStyle(size: 30))
            Button { state.flip() } label: { Image(systemName: "arrow.up.arrow.down") }.buttonStyle(RoundButtonStyle(size: 30))
            Spacer()
            Button { state.newBoard() } label: { Image(systemName: "plus") }
                .buttonStyle(RoundButtonStyle(size: 30)).help("New game")
            SaveButton()
        }
    }

    /// A player's name with their clock on the right, above or below the board.
    private func player(white: Bool) -> some View {
        HStack(spacing: 6) {
            Text(white ? state.whiteName : state.blackName)
                .font(Theme.ui(11.5, .medium)).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 0)
            ClockFace(white: white, compact: true)
        }
        .padding(.trailing, EvalBar.width + 8)
    }

    private var importRow: some View {
        HStack(spacing: 6) {
            TextField("Paste a PGN, FEN or chess.com link", text: $text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .padding(.horizontal, 9).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.line))
                .onSubmit(load)
            Button("Load", action: load).buttonStyle(FlatButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button { state.pasteGame() } label: { Image(systemName: "doc.on.clipboard") }
                .buttonStyle(FlatButtonStyle()).help("Load from the clipboard")
        }
    }

    private var footer: some View {
        HStack {
            if let notice = state.notice {
                Text(notice).font(Theme.ui(11)).foregroundStyle(Theme.fail).lineLimit(1)
            }
            Spacer()
            Button("Open Chess") { MainWindow.show(state) }.buttonStyle(FlatButtonStyle())
            Button("Quit") { NSApp.terminate(nil) }.buttonStyle(FlatButtonStyle()).keyboardShortcut("q")
        }
    }

    private func load() {
        state.quickLoad(text)
        text = ""
    }
}

/// The menu bar icon: the white knight as a template image, so macOS tints
/// it to match the menu bar.
struct MenuBarKnight: View {
    var body: some View {
        Image(nsImage: Self.image)
    }

    @MainActor private static let image: NSImage = {
        let source = PieceArt.svg["wN"].flatMap { NSImage(data: Data($0.utf8)) } ?? NSImage()
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            source.draw(in: rect)
            return true
        }
        image.isTemplate = true
        return image
    }()
}
