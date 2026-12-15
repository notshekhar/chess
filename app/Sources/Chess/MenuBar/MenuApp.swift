import SwiftUI

/// The menu bar's Chess: a small app of its own with its own board, game,
/// engine and puzzles (AppState.menu), so nothing here moves the window. A
/// top bar (live status, pop out, the window, quit), the open tab, and a tab
/// bar for your games, the board and puzzles. It shows in the menu bar's
/// drop-down, or popped out in a window that stays on screen.
struct MenuApp: View {
    @Environment(AppState.self) private var state
    @AppStorage("menuTab") private var tab = MenuTab.board
    var poppedOut = false

    static let boardSize: CGFloat = 320
    static let width = boardSize + EvalBar.width + 8 + 2 * padding
    /// Every tab gets the board tab's height, so the window never jumps.
    /// 478 before the engine row, plus its 20 pt and a 10 pt gap.
    static let contentHeight: CGFloat = 508
    static let padding: CGFloat = 14

    var body: some View {
        VStack(spacing: 12) {
            MenuTopBar(poppedOut: poppedOut, popOut: popOut)
            page.frame(height: Self.contentHeight, alignment: .top)
            if let notice = state.notice {
                Text(notice).font(Theme.ui(11)).foregroundStyle(Theme.fail).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            MenuTabBar(tab: $tab)
        }
        .padding(Self.padding)
        .frame(width: Self.width)
        .background(Theme.page)
        .background(MenuWindowReader())
        .preferredColorScheme(.dark)
        .onAppear(perform: state.cameOnScreen)
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case .games: MenuGamesTab { tab = .board }.transition(.opacity)
        case .board: MenuBoardTab().transition(.opacity)
        case .moves: MenuMovesTab().transition(.opacity)
        case .puzzles: MenuPuzzlesTab().transition(.opacity)
        }
    }

    private func popOut() {
        MenuStatusItem.shared.closeDropDown()
        MenuPopout.show()
    }
}

/// The name, the live game's pill and sync button when one is followed, and
/// pop out (or close, once popped out), the window and quit.
private struct MenuTopBar: View {
    @Environment(AppState.self) private var state
    let poppedOut: Bool
    let popOut: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            MenuBarKnight().foregroundStyle(Theme.accentSoft)
            Text("Chess").font(Theme.ui(14, .semibold)).foregroundStyle(Theme.text)
            if state.following != nil {
                LivePill().padding(.leading, 2)
                LiveSyncButton()
            }
            Spacer(minLength: 0)
            UpdatePill()
            LocalGamePill()
            if poppedOut {
                Button { MenuPopout.close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(IconButtonStyle()).help("Close this window (the board stays in the menu bar)")
            } else {
                Button(action: popOut) { Image(systemName: "pip.exit") }
                    .buttonStyle(IconButtonStyle()).help("Pop out: keep this board on screen in its own window")
            }
            Menu {
                if !poppedOut { Button("Pop Out", action: popOut) }
                Button("Open Chess Window") { MainWindow.show(.shared) }
                Button("Settings…") {
                    MainWindow.show(.shared)
                    AppState.shared.open(.settings)
                }
                Divider()
                Button("Quit Chess") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(Theme.dim)
        }
        .frame(height: 26)
        // Popped out, the header is the title bar: drag it to move the window.
        .background { if poppedOut { WindowDragArea() } }
    }
}

/// A challenge waiting, or your move in a local game: the window's board
/// plays those, so this opens it on the Local page.
private struct LocalGamePill: View {
    private let window = AppState.shared

    var body: some View {
        if let text {
            Button {
                MainWindow.show(window)
                window.open(.local)
            } label: {
                Text(text).font(Theme.caps(9.5)).tracking(0.6)
                    .foregroundStyle(Theme.chipText)
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(Capsule().fill(Theme.accentSoft))
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("Open the Local page")
        }
    }

    private var text: String? {
        if !window.incomingChallenges.isEmpty { return "CHALLENGE" }
        return window.yourLocalMove ? "YOUR MOVE" : nil
    }
}
