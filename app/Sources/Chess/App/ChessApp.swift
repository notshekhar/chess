import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let keys = KeyMonitor()
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState.shared
        state.sounds.silent = WindowShot.asked
        state.boot()
        // A screenshot run opens behind, so it can't steal the user's typing.
        MainWindow.show(state, activate: !WindowShot.asked)
        // Keys go to the board of the window they're typed in.
        keys.install { MenuWindows.owns($0) ? .menu : .shared }
        if !WindowShot.asked {
            MenuStatusItem.shared.install()
            Updater.shared.start()
        }
        quitCleanlyOnSignals()
        WindowShot.scheduleIfAsked(state)
        if let path = CommandLine.arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) {
            state.open(URL(fileURLWithPath: path))
        }
    }

    /// `kill` (SIGTERM) or ctrl-c: quit normally, so the engine is stopped too.
    private func quitCleanlyOnSignals() {
        signals = [SIGTERM, SIGINT].map { sig in
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            return source
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(AppState.shared.open)
    }

    /// chess-engine is Chess's child: it goes when Chess goes.
    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.shutdown()
        AppState.menu.shutdown()
    }

    /// Closing the window keeps Chess in the menu bar; Quit there really quits.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainWindow.show(AppState.shared)
        return true
    }
}

struct ChessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var state = AppState.shared

    /// The window itself is MainWindow and the menu bar's knight is
    /// MenuStatusItem; the scene carries the menus.
    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                CommandGroup(after: .appInfo) {
                    Button(Updater.shared.newVersion.map { "Update to \($0.version)…" } ?? "Check for Updates…") { state.showUpdates() }
                        .disabled(!Updater.shared.canInstall)
                }
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { state.open(.settings) }.keyboardShortcut(",")
                }
                CommandGroup(replacing: .newItem) {
                    Button("New Game") { state.newBoard() }.keyboardShortcut("n")
                    Button("Play a Bot…") { state.openBotPicker() }.keyboardShortcut("p")
                    Button("Puzzles") { state.openPuzzles() }.keyboardShortcut("p", modifiers: [.command, .shift])
                    Button("Open PGN…") { state.openGamePanel() }.keyboardShortcut("o")
                    Button("Import PGN or FEN…") { state.openImport(.paste) }.keyboardShortcut("i")
                    Button("Import from Chess.com…") { state.openImport(.chessCom) }.keyboardShortcut("i", modifiers: [.command, .shift])
                    Button("Import from Lichess…") { state.openImport(.lichess) }.keyboardShortcut("i", modifiers: [.command, .option])
                    Button("Load from Clipboard") { state.pasteGame() }.keyboardShortcut("v", modifiers: [.command, .shift])
                    Divider()
                    Button("Save Game…") { state.askToSave() }.keyboardShortcut("s")
                    Button("Saved Games…") { state.openImport(.saved) }.keyboardShortcut("o", modifiers: [.command, .shift])
                }
                CommandGroup(before: .sidebar) {
                    Button("Analyse") { state.open(.analyse) }.keyboardShortcut("1")
                    Button("Play a Bot") { state.open(.play) }.keyboardShortcut("2")
                    Button("Puzzles") { state.open(.puzzles) }.keyboardShortcut("3")
                    Button("Play on This Network") { state.open(.local) }.keyboardShortcut("4")
                    Divider()
                    Button(state.showSidebar ? "Hide Games Panel" : "Show Games Panel") { state.toggleSidebar() }
                        .keyboardShortcut("b")
                    Divider()
                }
                CommandMenu("Board") {
                    Button("Flip Board") { state.flip() }.keyboardShortcut("f", modifiers: [.command, .shift])
                    Button(state.live.enabled ? "Turn Engine Off" : "Turn Engine On") { state.setEngine(!state.live.enabled) }
                        .keyboardShortcut("e", modifiers: [.command, .shift])
                    Button(state.evalBarOnly ? "Hide Eval Bar When Engine Is Off" : "Keep Eval Bar When Engine Is Off") { state.setEvalBarOnly(!state.evalBarOnly) }
                        .keyboardShortcut("b", modifiers: [.command, .shift])
                    Button(state.lineArrows ? "Show Only the Best Move's Arrow" : "Show Arrows for Every Line") { state.setLineArrows(!state.lineArrows) }
                        .keyboardShortcut("a", modifiers: [.command, .shift])
                    Button("Go Deeper") { state.goDeeper() }.keyboardShortcut("d", modifiers: [.command, .shift])
                    Button(state.soundEnabled ? "Mute Sounds" : "Unmute Sounds") { state.toggleSound() }
                        .keyboardShortcut("m", modifiers: [.command, .shift])
                    Divider()
                    Button("Start") { state.first() }.keyboardShortcut(.upArrow, modifiers: .command)
                    Button("End") { state.last() }.keyboardShortcut(.downArrow, modifiers: .command)
                }
            }
    }
}
