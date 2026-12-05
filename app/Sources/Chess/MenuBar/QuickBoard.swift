import SwiftUI

/// The menu bar's quick board: the same game as the window, on a smaller
/// board with both clocks and the engine's view. Laid out like the window:
/// what's on the board and its actions at the top, a paste box below, and a
/// way into each of the window's places. Closing the window leaves this running.
struct QuickBoard: View {
    @Environment(AppState.self) private var state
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
            QuickPasteBox()
            places
            if let notice = state.notice {
                Text(notice).font(Theme.ui(11)).foregroundStyle(Theme.fail).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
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
                Text(state.boardTitle).font(Theme.ui(12.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(state.liveLines.first?.san.prefix(6).joined(separator: " ") ?? (state.engineName ?? "Starting engine…"))
                    .font(Theme.ui(11)).foregroundStyle(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { state.newBoard() } label: { Image(systemName: "plus") }
                .buttonStyle(IconButtonStyle()).help("New game")
            Button { MainWindow.show(state) } label: { Image(systemName: "macwindow") }
                .buttonStyle(IconButtonStyle()).help("Open the Chess window")
            Menu {
                Button("Open Chess") { MainWindow.show(state) }
                Divider()
                Button("Quit Chess") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(Theme.dim)
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                navButton("backward.end.fill") { state.first() }
                navButton("chevron.left") { state.back() }
                navButton("chevron.right") { state.forward() }
                navButton("forward.end.fill") { state.last() }
            }
            .padding(3)
            .background(Capsule().fill(Theme.card))
            Button { state.flip() } label: { Image(systemName: "arrow.up.arrow.down") }
                .buttonStyle(RoundButtonStyle(size: 30)).help("Flip the board")
            Spacer()
            if state.shownGame == nil { SaveButton() }
        }
    }

    private func navButton(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(RoundButtonStyle(size: 28))
    }

    /// The window's places, each opening the window there.
    private var places: some View {
        HStack(spacing: 6) {
            ForEach([Destination.play, .puzzles], id: \.self) { place in
                Button {
                    MainWindow.show(state)
                    state.open(place)
                } label: {
                    Label(place.title, systemImage: place.symbol).frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle())
            }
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
}

/// One box for any game: type or paste a PGN, FEN, or a chess.com or
/// Lichess link and press Return; the clipboard button loads what's copied.
private struct QuickPasteBox: View {
    @Environment(AppState.self) private var state
    @State private var text = ""

    var body: some View {
        HStack(spacing: 6) {
            TextField("Paste a PGN, FEN or game link", text: $text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .onSubmit(load)
            Button { state.pasteGame() } label: { Image(systemName: "doc.on.clipboard") }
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
