import SwiftUI

/// The bar the window buttons sit in: the game's name on the left; New game,
/// Import, Save and the engine's state on the right. With the sidebar hidden it also
/// makes room for the window buttons and offers the sidebar toggle.
struct TopBar: View {
    @Environment(AppState.self) private var state
    /// Room for the window buttons when the sidebar isn't holding them.
    private static let windowButtons: CGFloat = 78

    var body: some View {
        HStack(spacing: 8) {
            if !state.showSidebar {
                SidebarToggle().padding(.trailing, 4)
            }
            title
            if state.following != nil { LivePill() }
            Spacer(minLength: 12)
            NewGameButton()
            PlayBotButton()
            ImportMenu()
            SaveButton()
            EnginePill()
        }
        .padding(.leading, state.showSidebar ? 20 : Self.windowButtons)
        .padding(.trailing, 16)
        .frame(height: MainWindow.barHeight)
        .background(Theme.bar, ignoresSafeAreaEdges: [])
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.tags.isEmpty ? "Analysis board" : "\(state.whiteName) vs \(state.blackName)")
                .font(Theme.ui(14, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
            Text(subtitle).font(Theme.ui(11)).foregroundStyle(Theme.dim).lineLimit(1)
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let event = state.tags["Event"], !event.isEmpty, event != "?" { parts.append(event) }
        if let date = state.tags["Date"], !date.contains("?") { parts.append(date) }
        if let headline = state.headline { parts.append("\(headline.title) \(headline.subtitle)".trimmingCharacters(in: .whitespaces)) }
        if parts.isEmpty { parts.append(state.savedID == nil ? "Play moves or import a game" : "Saved game") }
        return parts.joined(separator: " · ")
    }
}

/// Shown while a game still being played is followed: a pulsing red dot and
/// LIVE. Clicking it stops following (the moves so far stay).
private struct LivePill: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.stopFollowing() } label: {
            HStack(spacing: 6) {
                TimelineView(.periodic(from: .now, by: 0.8)) { context in
                    let on = Int(context.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 0
                    Circle().fill(Theme.fail).frame(width: 7, height: 7).opacity(on ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.6), value: on)
                }
                Text("LIVE").font(Theme.caps(10.5)).tracking(0.8).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(Theme.fail.opacity(0.16)))
            .overlay(Capsule().stroke(Theme.fail.opacity(0.5)))
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help("Following this game as it's played; new moves appear every few seconds. Click to stop.")
    }
}

/// Clears the board for a fresh game from the starting position.
private struct NewGameButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.newBoard() } label: { Label("New game", systemImage: "plus") }
            .labelStyle(.titleAndIcon)
            .buttonStyle(FlatButtonStyle())
            .help("Start a new game (⌘N)")
    }
}

/// Opens the bot picker beside the board.
private struct PlayBotButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.openBotPicker() } label: { Label("Play bot", systemImage: "cpu") }
            .labelStyle(.titleAndIcon)
            .buttonStyle(FlatButtonStyle())
            .help("Play a game against a bot (⌘P)")
    }
}

/// One button for every way a game comes in.
private struct ImportMenu: View {
    @Environment(AppState.self) private var state
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.down")
                Text("Import")
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(Theme.dim)
            }
        }
        .buttonStyle(FlatButtonStyle())
        .help("Import a game")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                row("Paste PGN or FEN…", "doc.text", "⌘I") { state.openImport(.paste) }
                row("From clipboard", "doc.on.clipboard", "⇧⌘V") { state.pasteGame() }
                row("Chess.com game or player…", "globe", "⇧⌘I") { state.openImport(.chessCom) }
                row("Lichess game or player…", "globe.europe.africa", "⌥⌘I") { state.openImport(.lichess) }
                row("Open .pgn file…", "folder", "⌘O") { state.openGamePanel() }
            }
            .padding(6)
            .background(Theme.card)
        }
    }

    private func row(_ title: String, _ symbol: String, _ keys: String, _ action: @escaping () -> Void) -> some View {
        Button {
            open = false
            action()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).frame(width: 16).foregroundStyle(Theme.dim)
                Text(title)
                Spacer(minLength: 16)
                Text(keys).font(Theme.ui(11)).foregroundStyle(Theme.faint)
            }
            .frame(width: 250)
        }
        .buttonStyle(MenuRowStyle())
    }
}

/// Saves the board as it stands; says "Saved" for a moment after.
struct SaveButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button {
            // The menu bar's board saves too; the name box lives in the window.
            MainWindow.show(state)
            state.askToSave()
        } label: {
            Label(state.justSaved ? "Saved" : "Save", systemImage: state.justSaved ? "checkmark" : "bookmark.fill")
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(FlatButtonStyle(prominent: true))
        .help(state.savedID == nil ? "Save this game and its analysis (⌘S)" : "Update the saved game (⌘S)")
    }
}

/// The engine's state as a capsule: a light and its name.
private struct EnginePill: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let (word, color): (String, Color) =
            if let name = state.engineName { (name, Theme.good) }
            else if state.engineProblem != nil { ("No engine", Theme.fail) }
            else { ("Starting…", Theme.dim) }
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(word).font(Theme.ui(11.5, .medium)).foregroundStyle(Theme.dim)
        }
        .padding(.horizontal, 10).frame(height: 28)
        .background(Capsule().fill(Theme.card))
        .help(state.engineProblem ?? "Stockfish runs locally through chess-engine")
    }
}
