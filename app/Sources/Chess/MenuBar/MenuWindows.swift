import AppKit
import SwiftUI

/// The windows the menu bar app is showing in (its drop-down and its
/// popped-out window), so a key typed in one goes to the menu's board.
@MainActor
enum MenuWindows {
    private static var windows: [ObjectIdentifier: NSWindow] = [:]

    static func owns(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return windows[ObjectIdentifier(window)] != nil
    }

    static func add(_ window: NSWindow) { windows[ObjectIdentifier(window)] = window }
}

/// Tells MenuWindows which window the view it's on is in.
struct MenuWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { WindowProbe() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowProbe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { MenuWindows.add(window) }
        }
    }
}

/// The menu bar app popped out: the same app in a small window that stays
/// on top of other windows, on every Space, until you close it. While it's
/// open the menu bar's knight brings it forward instead of dropping down.
@MainActor
enum MenuPopout {
    private static var window: NSWindow?

    static var isOpen: Bool { window?.isVisible == true }

    static func show() {
        let window = Self.window ?? make()
        Self.window = window
        // In front of everything, even with Chess in the background, without
        // activating Chess (that would bring its main window up too).
        window.orderFrontRegardless()
        window.makeKey()
        AppState.menu.cameOnScreen()
    }

    static func close() { window?.close() }

    static func make() -> NSWindow {
        // Under the hidden title bar too: its buttons are gone, so its strip is just space.
        let host = NSHostingView(rootView: MenuApp(poppedOut: true).ignoresSafeArea().environment(AppState.menu))
        // A panel that doesn't activate Chess, so the main window stays where it is.
        let window = KeyablePanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Chess board"
        // The app draws its own close button in its top bar.
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = NSColor(Theme.page)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        window.setFrameAutosaveName("ChessPopout")
        // Only where it was is remembered; its size is always the app's.
        window.setContentSize(host.fittingSize)
        return window
    }
}

/// Drags its window when pressed: a title bar for a window without one.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
}
