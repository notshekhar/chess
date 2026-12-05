import AppKit
import SwiftUI

/// Right-button drags over the board, which SwiftUI gestures can't see. The
/// view lets every click through and watches right-button events with a
/// local monitor, reporting points in its own top-left coordinates.
struct RightDragCatcher: NSViewRepresentable {
    var onDrag: (CGPoint, CGPoint) -> Void
    var onEnd: (CGPoint, CGPoint) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.handlers = (onDrag, onEnd)
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) { view.handlers = (onDrag, onEnd) }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) { view.removeMonitor() }

    final class CatcherView: NSView {
        var handlers: ((CGPoint, CGPoint) -> Void, (CGPoint, CGPoint) -> Void)?
        private var monitor: Any?
        private var start: CGPoint?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .rightMouseDragged, .rightMouseUp]) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard event.window === window else { return event }
            let point = convert(event.locationInWindow, from: nil)
            switch event.type {
            case .rightMouseDown:
                guard bounds.contains(point) else { return event }
                start = point
                handlers?.0(point, point)
            case .rightMouseDragged:
                guard let start else { return event }
                handlers?.0(start, point)
            case .rightMouseUp:
                guard let start else { return event }
                handlers?.1(start, point)
                self.start = nil
            default:
                return event
            }
            return nil
        }
    }
}
