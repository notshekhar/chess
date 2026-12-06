import AppKit
import SwiftUI

/// Chess's one window, made in AppKit like Reel's: an empty unified toolbar
/// gives the title bar its tall modern height with the window buttons centred
/// in it, and the SwiftUI top bar draws underneath.
@MainActor
enum MainWindow {
    /// The title bar's height with a unified toolbar; the top bar matches it.
    static let barHeight: CGFloat = 52
    static let title = "Chess"
    private static var window: NSWindow?
    private static var focusing: Any?

    /// Being looked at: Chess is the app in use and its window is up. Any
    /// sliver showing behind another app doesn't count, or a game watched
    /// in a browser over it would never gather unseen moves.
    static var isShowing: Bool {
        guard let window, window.isVisible, !window.isMiniaturized else { return false }
        return NSApp.isActive && window.occlusionState.contains(.visible)
    }
    private static var doubleClicks: Any?
    private static let minSize = NSSize(width: 1120, height: 720)

    /// Shows the window and puts Chess back in the Dock (this is also what
    /// makes `swift run` behave like a proper app).
    static func show(_ state: AppState, activate: Bool = true) {
        let window = Self.window ?? make(state)
        Self.window = window
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        if activate { NSApp.activate(ignoringOtherApps: true) }
        // SwiftUI focuses the sidebar's filter on its own; the board wants the keys.
        DispatchQueue.main.async { window.makeFirstResponder(nil) }
    }

    /// With the window closed, Chess lives on in the menu bar only.
    private static var closing: Any?
    private static func leaveDockOnClose(_ window: NSWindow) {
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private static func make(_ state: AppState) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1560, height: 900),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        let toolbar = NSToolbar(identifier: "chess.main")
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = title
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.backgroundColor = NSColor(Theme.page)
        window.minSize = minSize
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView().environment(state))
        window.center()
        window.setFrameAutosaveName("ChessMain")
        zoomOnDoubleClick(window)
        leaveDockOnClose(window)
        focusing = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated { state.cameOnScreen() }
        }
        return window
    }

    /// SwiftUI covers the title bar, so AppKit never sees a double-click
    /// there; catch it first and do what a title bar does.
    private static func zoomOnDoubleClick(_ window: NSWindow) {
        doubleClicks = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            guard event.window === window, event.clickCount == 2,
                  let height = window.contentView?.bounds.height,
                  event.locationInWindow.y >= height - barHeight else { return event }
            // System Settings › Desktop & Dock › "Double-click a window's title bar to".
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.performMiniaturize(nil)
            case "None": return event
            default: window.zoom(nil)
            }
            return nil
        }
    }
}
