import SwiftUI

/// The strip across the top of the window, as in loop's desktop app: the
/// window buttons and the games-panel toggle over the rail and panel, then
/// where you are as a breadcrumb lined up with the board, and only this
/// game's own actions on the right.
struct TopBar: View {
    @Environment(AppState.self) private var state
    /// Room for the window buttons, which AppKit draws at the strip's left.
    private static let windowButtons: CGFloat = 78

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                Color.clear.frame(width: Self.windowButtons)
                SidebarToggle()
                Spacer(minLength: 0)
            }
            .frame(width: leadingWidth, alignment: .leading)
            Breadcrumb().padding(.leading, 24)
            if state.following != nil {
                LivePill().padding(.leading, 10)
                LiveSyncButton().padding(.leading, 4)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                if state.shownGame == nil, state.page != .appearance { SaveButton() }
                EnginePill()
            }
        }
        .padding(.trailing, 16)
        .frame(height: MainWindow.barHeight)
        .background(Theme.page, ignoresSafeAreaEdges: [])
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    /// The breadcrumb starts where the board's side of the window does.
    private var leadingWidth: CGFloat {
        max(Self.windowButtons + 40, Rail.width + (state.showSidebar ? Sidebar.width : 0))
    }
}

/// "Analyse / Carlsen vs Nakamura", then the event, date or verdict, dimmed.
private struct Breadcrumb: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            Text(state.page.title).foregroundStyle(onBoard ? Theme.dim : Theme.text)
            // Settings has no game on screen, so it names only itself.
            if onBoard {
                Text("/").foregroundStyle(Theme.faint)
                Text(state.boardTitle).foregroundStyle(Theme.text).fontWeight(.semibold)
            }
            if onBoard, let detail = state.boardDetail {
                Text(detail).font(Theme.ui(12)).foregroundStyle(Theme.faint).padding(.leading, 4)
            }
        }
        .font(Theme.ui(13.5, .medium))
        .lineLimit(1)
    }

    private var onBoard: Bool { state.page != .appearance }
}

extension AppState {
    /// What's on the board, in a few words.
    var boardTitle: String {
        if let puzzle { return "Puzzle \(puzzle.puzzle.id)" }
        if tags["White"] == nil, tags["Black"] == nil { return savedTitle ?? "New game" }
        return "\(whiteName) vs \(blackName)"
    }

    /// The event, date and review verdict, when there are any.
    var boardDetail: String? {
        if let puzzle { return "Rated \(puzzle.puzzle.rating)" }
        var parts: [String] = []
        if let event = tags["Event"], !event.isEmpty, event != "?", event != Self.botEvent { parts.append(event) }
        if let date = tags["Date"], !date.contains("?") { parts.append(date) }
        if let headline { parts.append("\(headline.title) \(headline.subtitle)".trimmingCharacters(in: .whitespaces)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Shown while a game still being played is followed: a pulsing red dot and
/// LIVE. Clicking it stops following (the moves so far stay).
private struct LivePill: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.stopFollowing() } label: {
            HStack(spacing: 6) {
                LiveDot()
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

/// Checks the live game now, for when it looks stuck; spins while it does.
private struct LiveSyncButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.syncLiveNow() } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .rotationEffect(.degrees(state.liveSyncing ? 360 : 0))
                .animation(state.liveSyncing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                           value: state.liveSyncing)
        }
        .buttonStyle(IconButtonStyle())
        .disabled(state.liveSyncing)
        .help("Sync now: fetch the latest moves and clocks")
    }
}

/// A game still being played: a red dot that pulses, in the LIVE pill and the games list.
struct LiveDot: View {
    var size: CGFloat = 7

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.8)) { context in
            let on = Int(context.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 0
            Circle().fill(Theme.fail).frame(width: size, height: size).opacity(on ? 1 : 0.35)
                .animation(.easeInOut(duration: 0.6), value: on)
        }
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
            Label("Save", systemImage: "bookmark.fill")
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(FlatButtonStyle(prominent: true))
        .help("Save this game and its analysis; from then on it saves itself (⌘S)")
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
