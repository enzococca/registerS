import AppKit
import AVFoundation

/// Floating, always-on-top camera panel that other apps cannot cover; part of the display, so it is recorded.
@MainActor
final class CameraWindowController: NSObject {
    private var panel: NSPanel?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.enzo.registers.mac.camera")
    var windowNumber: Int? { panel?.windowNumber }

    func show() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            throw NSError(domain: "Camera", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Camera non autorizzata")])
        }
        if panel == nil {
            session.beginConfiguration()
            session.sessionPreset = .vga640x480
            guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                session.commitConfiguration()
                throw NSError(domain: "Camera", code: 2, userInfo: [NSLocalizedDescriptionKey: String(localized: "Camera frontale non disponibile")])
            }
            session.addInput(input)
            session.commitConfiguration()

            let size = NSSize(width: 240, height: 180)
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let origin = NSPoint(x: screen.maxX - size.width - 24, y: screen.minY + 24)
            let p = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.isMovableByWindowBackground = true
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.hidesOnDeactivate = false
            let content = NSView(frame: NSRect(origin: .zero, size: size))
            content.wantsLayer = true
            content.layer?.cornerRadius = 14
            content.layer?.masksToBounds = true
            content.layer?.backgroundColor = NSColor.black.cgColor
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = content.bounds
            preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            if let conn = preview.connection, conn.isVideoMirroringSupported { conn.automaticallyAdjustsVideoMirroring = false; conn.isVideoMirrored = true }
            content.layer?.addSublayer(preview)
            p.contentView = content
            panel = p
        }
        panel?.orderFrontRegardless()
        queue.async { [session] in if !session.isRunning { session.startRunning() } }
    }

    func hide() {
        queue.async { [session] in if session.isRunning { session.stopRunning() } }
        panel?.orderOut(nil)
    }
}
