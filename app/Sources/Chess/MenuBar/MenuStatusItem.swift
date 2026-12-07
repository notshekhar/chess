import AppKit
import SwiftUI

/// The knight in the menu bar, made in AppKit so a click can do the right
/// thing: it opens the menu bar app if it's closed and closes it if it's
/// open, the popped-out window too (it stays on top, so it's always in view).
/// Next to the knight: "VS" when someone on the network challenges you,
/// "MOVE" when it's your move in a local game and the window is away, "+3"
/// when live games have moves you haven't seen, or "LIVE" while any game is
/// still being played.
@MainActor
final class MenuStatusItem: NSObject {
    static let shared = MenuStatusItem()
    private var item: NSStatusItem?
    private let dropDown = MenuDropDown()

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarKnight.image
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(clicked)
        self.item = item
        showMark()
    }

    func closeDropDown() { dropDown.close() }

    var isDroppedDown: Bool { dropDown.isShown }

    @objc private func clicked() {
        if MenuPopout.isOpen { return MenuPopout.close() }
        guard let button = item?.button else { return }
        dropDown.toggle(under: button)
    }

    /// Redrawn whenever the counts it reads change.
    private func showMark() {
        let title = withObservationTracking { Self.mark(AppState.shared) } onChange: {
            Task { @MainActor in self.showMark() }
        }
        item?.button?.attributedTitle = NSAttributedString(string: title.map { " " + $0 } ?? "", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold),
        ])
    }

    private static func mark(_ state: AppState) -> String? {
        if !state.incomingChallenges.isEmpty { return "VS" }
        if state.yourLocalMove, !(state.onScreen && state.page == .local) { return "MOVE" }
        if state.unseenMoveCount > 0 { return "+\(state.unseenMoveCount)" }
        return state.liveGameCount > 0 ? "LIVE" : nil
    }
}

/// The app dropped down under the knight: a rounded panel in the app's own
/// colour, with no arrow, that goes away when you click anywhere else.
///
/// It closes on a click outside it, never on losing focus: with Chess in the
/// background, pressing inside a non-activating panel takes its focus away,
/// so closing on that shut it the moment you grabbed a piece (found 2026-12-06).
@MainActor
private final class MenuDropDown {
    private static let gap: CGFloat = 6
    private static let corner: CGFloat = 12
    private lazy var panel = makePanel()
    private let outsideClicks = OutsideClicks()

    func toggle(under button: NSStatusBarButton) {
        panel.isVisible ? close() : show(under: button)
    }

    private(set) var isShown = false

    func close() {
        isShown = false
        outsideClicks.stop()
        panel.orderOut(nil)
        litKnight?.highlight(false)
    }

    /// The knight it hangs from, lit while it's open like a menu's title.
    private weak var litKnight: NSStatusBarButton?

    private func show(under button: NSStatusBarButton) {
        guard let knight = button.window?.convertToScreen(button.convert(button.bounds, to: nil)),
              let screen = button.window?.screen ?? NSScreen.main,
              let host = panel.contentView else { return }
        let size = host.fittingSize
        var x = knight.midX - size.width / 2
        x = min(max(x, screen.visibleFrame.minX + Self.gap), screen.visibleFrame.maxX - size.width - Self.gap)
        panel.setFrame(NSRect(x: x, y: knight.minY - Self.gap - size.height, width: size.width, height: size.height), display: true)
        // Key without activating Chess: activating would bring the window up too.
        panel.makeKeyAndOrderFront(nil)
        isShown = true
        litKnight = button
        button.highlight(true)
        // A press on the knight is left to its own click, which toggles. Counted
        // as outside, it closed the panel and the click opened it straight
        // back: with Chess in the background that press reaches only the
        // global monitor, which can't tell it's ours (found 2026-12-07).
        let knightFrame = { button.window.map { $0.convertToScreen(button.convert(button.bounds, to: nil)) } }
        outsideClicks.start(keeping: [panel, button.window], sparing: knightFrame) { [weak self] in self?.close() }
        AppState.menu.cameOnScreen()
    }

    private func makePanel() -> NSPanel {
        let panel = KeyablePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: MenuApp().environment(AppState.menu))
        host.wantsLayer = true
        host.layer?.cornerRadius = Self.corner
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        host.layer?.borderWidth = 1
        host.layer?.borderColor = NSColor(Theme.hairline).cgColor
        panel.contentView = host
        return panel
    }
}

/// A borderless panel that can still take typing (the paste box).
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Watches for a mouse press outside some windows: in another app, or in one
/// of ours that isn't kept (popovers opened from a kept window count as in).
@MainActor
private final class OutsideClicks {
    private var monitors: [Any] = []
    private static let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

    /// `spared`: a part of the screen whose presses never count (the knight).
    func start(keeping kept: [NSWindow?], sparing spared: @escaping @MainActor () -> NSRect?,
               outside: @escaping @MainActor () -> Void) {
        stop()
        let keep = kept.compactMap { $0 }
        let onSpared = { spared()?.contains(NSEvent.mouseLocation) == true }
        let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: Self.presses) { _ in
            MainActor.assumeIsolated { if !onSpared() { outside() } }
        }
        let ours = NSEvent.addLocalMonitorForEvents(matching: Self.presses) { event in
            if !Self.isInside(event.window, keep), !onSpared() { outside() }
            return event
        }
        monitors = [elsewhere, ours].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    /// A kept window, or a popover or menu hanging off one.
    private static func isInside(_ window: NSWindow?, _ keep: [NSWindow]) -> Bool {
        var w = window
        while let current = w {
            if keep.contains(where: { $0 === current }) { return true }
            if current.className.contains("Popover") || current.level.rawValue > NSWindow.Level.popUpMenu.rawValue { return true }
            w = current.parent
        }
        return false
    }
}
