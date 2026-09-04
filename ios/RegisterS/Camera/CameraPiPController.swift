import AVFoundation
import AVKit
import UIKit

/// Front camera shown inline on the Home screen and, when the app is in the background,
/// as a floating Picture-in-Picture window (video-call style) that stays on screen and
/// is therefore captured by the screen recording.
@MainActor
final class CameraPiPController: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published private(set) var enabled = false
    @Published private(set) var isPiPActive = false
    static var isSystemWideSupported: Bool { AVCaptureSession().isMultitaskingCameraAccessSupported }

    let session = AVCaptureSession()
    private var pipController: AVPictureInPictureController?
    private let pipVC = AVPictureInPictureVideoCallViewController()
    private let pipLayer: AVCaptureVideoPreviewLayer
    private let sessionQueue = DispatchQueue(label: "com.enzo.registers.camera")

    /// Fills the PiP view controller and keeps the preview layer sized to its bounds.
    private final class PiPContentView: UIView {
        var previewLayer: AVCaptureVideoPreviewLayer? { didSet { if let l = previewLayer { layer.addSublayer(l); setNeedsLayout() } } }
        override func layoutSubviews() { super.layoutSubviews(); previewLayer?.frame = bounds }
    }
    private let pipContent = PiPContentView()

    override init() {
        pipLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init()
        pipLayer.videoGravity = .resizeAspectFill
        pipVC.preferredContentSize = CGSize(width: 180, height: 240)
        pipVC.view.backgroundColor = .black
        pipContent.frame = pipVC.view.bounds
        pipContent.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pipContent.backgroundColor = .black
        pipVC.view.addSubview(pipContent)
        pipContent.previewLayer = pipLayer
    }

    func makePreviewLayer() -> AVCaptureVideoPreviewLayer {
        let l = AVCaptureVideoPreviewLayer(session: session)
        l.videoGravity = .resizeAspectFill
        return l
    }

    func start() throws {
        guard !enabled else { return }
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            session.commitConfiguration()
            throw NSError(domain: "Camera", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Camera frontale non disponibile")])
        }
        session.addInput(input)
        if session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
        session.commitConfiguration()
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
        try? audio.setActive(true)
        sessionQueue.async { [session] in session.startRunning() }
        enabled = true
    }

    /// Attach PiP to a source view that is on screen (called by CameraPreview).
    func attachPiP(sourceView: UIView) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        if pipController != nil { return }
        let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: sourceView, contentViewController: pipVC)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        // Without multitasking camera access (iPhone without Apple's entitlement) the camera stops in the
        // background and the floating window would be black, so only float where the camera keeps running.
        pip.canStartPictureInPictureAutomaticallyFromInline = session.isMultitaskingCameraAccessSupported
        pipController = pip
    }

    func detachPiP() { pipController?.stopPictureInPicture(); pipController = nil }

    func stop() {
        detachPiP()
        sessionQueue.async { [session] in
            session.stopRunning()
            session.beginConfiguration()
            for i in session.inputs { session.removeInput(i) }
            session.commitConfiguration()
        }
        enabled = false
    }

    func layoutPiPLayer() { pipContent.frame = pipVC.view.bounds; pipContent.setNeedsLayout(); pipContent.layoutIfNeeded() }

    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.layoutPiPLayer() }
    }
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isPiPActive = true; self.layoutPiPLayer() }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isPiPActive = false }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in self.isPiPActive = false }
    }
}
