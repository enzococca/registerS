import AppKit
import QuartzCore

/// Yellow dot that follows the mouse and pulses on every click while recording. It lives in a
/// click-through floating panel that is kept in the capture, so viewers see where you point and press.
@MainActor
final class ClickHighlighter {
    private var panel: NSPanel?
    private var timer: Timer?
    private var wasPressed = false
    private let dot = CALayer()
    private let side: CGFloat = 140     // panel side: room for the click ripple around the dot
    private let dotSide: CGFloat = 44
    private let yellow = NSColor(calibratedRed: 1, green: 0.84, blue: 0, alpha: 1)
    var windowNumber: Int? { panel?.windowNumber }

    func show() {
        if panel == nil { panel = makePanel() }
        follow()
        panel?.orderFrontRegardless()
        timer?.invalidate()
        // Polling needs no event-monitoring permission and also sees clicks that land in other apps.
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func hide() {
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: side, height: side), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.ignoresMouseEvents = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        let content = NSView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        content.wantsLayer = true
        dot.bounds = CGRect(x: 0, y: 0, width: dotSide, height: dotSide)
        dot.position = CGPoint(x: side / 2, y: side / 2)
        dot.cornerRadius = dotSide / 2
        dot.borderWidth = 2.5
        dot.borderColor = yellow.cgColor
        dot.backgroundColor = yellow.withAlphaComponent(0.35).cgColor
        content.layer?.addSublayer(dot)
        p.contentView = content
        return p
    }

    private func follow() {
        guard let panel else { return }
        let m = NSEvent.mouseLocation
        panel.setFrameOrigin(NSPoint(x: m.x - side / 2, y: m.y - side / 2))
        let pressed = NSEvent.pressedMouseButtons != 0
        guard pressed != wasPressed else { return }
        wasPressed = pressed
        dot.backgroundColor = yellow.withAlphaComponent(pressed ? 0.75 : 0.35).cgColor
        dot.setAffineTransform(pressed ? CGAffineTransform(scaleX: 0.8, y: 0.8) : .identity)
        if pressed { ripple() }
    }

    /// Ring that expands from the dot and fades: marks the moment of the click.
    private func ripple() {
        guard let host = panel?.contentView?.layer else { return }
        let ring = CALayer()
        ring.bounds = dot.bounds
        ring.position = dot.position
        ring.cornerRadius = dotSide / 2
        ring.borderWidth = 3
        ring.borderColor = yellow.cgColor
        ring.opacity = 0
        host.addSublayer(ring)
        let scale = CABasicAnimation(keyPath: "transform.scale"); scale.fromValue = 1; scale.toValue = side / dotSide
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 0.9; fade.toValue = 0
        let group = CAAnimationGroup(); group.animations = [scale, fade]; group.duration = 0.45
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        ring.add(group, forKey: "ripple")
        CATransaction.commit()
    }
}
