import AppKit

/// Full-screen see-through overlay on the main display where the user drags the rectangle to record.
@MainActor
enum AreaSelector {
    private static var window: NSWindow?

    /// The chosen rectangle in display points with a top-left origin (what ScreenCaptureKit's `sourceRect` wants); nil on Esc.
    static func pick() async -> CGRect? {
        guard window == nil, let screen = NSScreen.screens.first else { return nil }
        return await withCheckedContinuation { (c: CheckedContinuation<CGRect?, Never>) in
            let w = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.level = .screenSaver
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.onDone = { rect in
                window?.orderOut(nil)
                window = nil
                NSCursor.arrow.set()
                // The view counts y from the bottom, the capture from the top.
                c.resume(returning: rect.map { CGRect(x: $0.minX, y: screen.frame.height - $0.maxY, width: $0.width, height: $0.height) })
            }
            w.contentView = view
            window = w
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            w.makeFirstResponder(view)
            NSCursor.crosshair.set()
        }
    }

    /// Borderless windows refuse key status by default; the overlay needs it for Esc.
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    private final class SelectionView: NSView {
        var onDone: ((CGRect?) -> Void)?
        private var origin: CGPoint?
        private var selection: CGRect?
        private static let minSide: CGFloat = 40

        override var acceptsFirstResponder: Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.black.withAlphaComponent(0.35).setFill()
            bounds.fill()
            if let selection {
                // Punch the selection out of the dimming, then outline it.
                NSColor.clear.setFill()
                selection.fill(using: .copy)
                NSColor(calibratedRed: 0.90, green: 0.22, blue: 0.21, alpha: 1).setStroke()
                let outline = NSBezierPath(rect: selection.insetBy(dx: 1, dy: 1))
                outline.lineWidth = 2
                outline.stroke()
            } else {
                let text = String(localized: "Trascina per scegliere l’area da registrare · Esc per annullare") as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor.white]
                let size = text.size(withAttributes: attrs)
                let box = NSRect(x: bounds.midX - size.width / 2 - 14, y: bounds.maxY - 80, width: size.width + 28, height: size.height + 16)
                NSColor.black.withAlphaComponent(0.75).setFill()
                NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
                text.draw(at: NSPoint(x: box.minX + 14, y: box.minY + 8), withAttributes: attrs)
            }
        }

        override func mouseDown(with event: NSEvent) {
            origin = convert(event.locationInWindow, from: nil)
            selection = nil
            needsDisplay = true
        }
        override func mouseDragged(with event: NSEvent) {
            guard let origin else { return }
            let p = convert(event.locationInWindow, from: nil)
            selection = CGRect(x: min(origin.x, p.x), y: min(origin.y, p.y), width: abs(p.x - origin.x), height: abs(p.y - origin.y)).intersection(bounds)
            needsDisplay = true
        }
        override func mouseUp(with event: NSEvent) {
            origin = nil
            guard let s = selection, s.width >= Self.minSide, s.height >= Self.minSide else {
                selection = nil // too small to be meant: start over
                needsDisplay = true
                return
            }
            onDone?(s)
        }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { onDone?(nil) } else { super.keyDown(with: event) }
        }
    }
}
