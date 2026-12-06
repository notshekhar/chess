import AppKit

/// The board's keys, handled before SwiftUI so they work wherever focus is,
/// except while a text box is in use. SwiftUI hands the sidebar's filter
/// focus on its own, so the arrows still step through the game from an
/// empty box, and clicking outside a text box gives the keys back to the board.
@MainActor
final class KeyMonitor {
    private var keys: Any?
    private var clicks: Any?

    /// `board` says which board a key typed in a window belongs to.
    func install(_ board: @escaping @MainActor (NSWindow?) -> AppState) {
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard !Self.belongsToTextBox(event), event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }
            return Self.handle(event, board(event.window)) ? nil : event
        }
        clicks = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            Self.dropTextFocus(unlessClickIsIn: event)
            return event
        }
    }

    private static let arrowKeys: Set<UInt16> = [123, 124, 125, 126, 115, 119]

    /// A focused text box gets every key while it holds text; an empty one
    /// gets all but the arrows, which have nothing in it to move through.
    private static func belongsToTextBox(_ event: NSEvent) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return false }
        return !editor.string.isEmpty || !arrowKeys.contains(event.keyCode)
    }

    private static func dropTextFocus(unlessClickIsIn event: NSEvent) {
        guard let window = event.window, window.firstResponder is NSTextView,
              let hit = window.contentView?.hitTest(event.locationInWindow) else { return }
        var view: NSView? = hit
        while let v = view {
            if v is NSTextField || v is NSTextView { return }
            view = v.superview
        }
        window.makeFirstResponder(nil)
    }

    private static func handle(_ event: NSEvent, _ state: AppState) -> Bool {
        if state.showImport || state.savePrompt != nil { return false }
        switch event.keyCode {
        case 123: state.back()                    // ←
        case 124: state.forward()                 // →
        case 126, 115: state.first()              // ↑, home
        case 125, 119: state.last()               // ↓, end
        case 53:                                  // esc
            if state.promotion != nil { state.cancelPromotion() } else { state.clearMarks() }
        case 49: state.setEngine(!state.live.enabled) // space
        default:
            switch event.charactersIgnoringModifiers {
            case "f": state.flip()
            case "x": state.goDeeper()
            case "m": state.toggleSound()
            default: return false
            }
        }
        return true
    }
}
