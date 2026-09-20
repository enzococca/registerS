import AVFoundation
import AVKit
import UIKit

/// How big the camera shows up: the floating window in the recording and the inline preview.
enum CameraWindowSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var title: String {
        switch self {
        case .small: String(localized: "Piccolo")
        case .medium: String(localized: "Medio")
        case .large: String(localized: "Grande")
        }
    }
    /// Long side of the window; the short side is 3/4 of it (the camera is 4:3).
    var longSide: CGFloat {
        switch self {
        case .small: 132
        case .medium: 200
        case .large: 280
        }
    }
    /// Long side of the inline preview on Home.
    var inlineLongSide: CGFloat {
        switch self {
        case .small: 96
        case .medium: 128
        case .large: 160
        }
    }
}

/// Front camera shown inline on the Home screen and, when the app is in the background,
/// as a floating Picture-in-Picture window (video-call style) that stays on screen and
/// is therefore captured by the screen recording.
@MainActor
final class CameraPiPController: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published private(set) var enabled = false
    @Published private(set) var isPiPActive = false
    /// True where the camera keeps running while the app is not frontmost (iPad with multitasking
    /// camera access); elsewhere the floating window would freeze, so it is not offered.
    @Published private(set) var keepsRunningInBackground = AVCaptureSession().isMultitaskingCameraAccessSupported
    /// True while the camera image is wider than tall, i.e. the device is held the way the lens sits.
    @Published private(set) var isLandscape = false
    @Published var size = CameraWindowSize(rawValue: UserDefaults.standard.string(forKey: "cameraWindowSize") ?? "") ?? .medium {
        didSet { UserDefaults.standard.set(size.rawValue, forKey: Self.sizeKey); applyWindowSize() }
    }
    private static let sizeKey = "cameraWindowSize"

    /// Size of the inline preview on Home, in the same proportion as the floating window.
    var inlineSize: CGSize { Self.frame(longSide: size.inlineLongSide, landscape: isLandscape) }

    let session = AVCaptureSession()
    private var pipController: AVPictureInPictureController?
    private weak var pipSourceView: UIView?
    private let pipVC = AVPictureInPictureVideoCallViewController()
    private weak var inlineHost: UIView?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObserver: NSKeyValueObservation?
    private var possibleObserver: NSKeyValueObservation?
    private var wantsFloating = false
    private let sessionQueue = DispatchQueue(label: "com.enzo.registers.camera")

    /// The single preview of `session`: a second `AVCaptureVideoPreviewLayer` on the same session
    /// leaves the PiP window black, so this one view moves between the inline host on Home and the
    /// PiP content view instead of each of them owning a layer.
    private final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    private let previewView = PreviewView()

    override init() {
        super.init()
        previewView.backgroundColor = .black
        previewView.previewLayer.session = session
        previewView.previewLayer.videoGravity = .resizeAspectFill
        pipVC.view.backgroundColor = .black
        applyWindowSize()
        move(previewView, into: pipVC.view)
        for name in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.interruptionEndedNotification, AVCaptureSession.runtimeErrorNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(logSessionEvent(_:)), name: name, object: session)
        }
    }

    @objc private nonisolated func logSessionEvent(_ note: Notification) {
        let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).map(String.init) ?? "-"
        let error = (note.userInfo?[AVCaptureSessionErrorKey] as? NSError)?.localizedDescription ?? "-"
        DebugLog.append("camera", "\(note.name.rawValue) reason=\(reason) error=\(error)")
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
        let multitasking = session.isMultitaskingCameraAccessSupported
        if multitasking { session.isMultitaskingCameraAccessEnabled = true }
        session.commitConfiguration()
        keepsRunningInBackground = multitasking
        followDeviceRotation(of: device)
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
        try? audio.setActive(true)
        sessionQueue.async { [session] in session.startRunning() }
        enabled = true
        DebugLog.append("camera", "started multitasking=\(multitasking)")
    }

    private static func frame(longSide: CGFloat, landscape: Bool) -> CGSize {
        landscape ? CGSize(width: longSide, height: longSide * 0.75) : CGSize(width: longSide * 0.75, height: longSide)
    }

    private func applyWindowSize() {
        pipVC.preferredContentSize = Self.frame(longSide: size.longSide, landscape: isLandscape)
    }

    /// Keep the image level with the horizon: without this the face stays sideways when the iPad
    /// is held in landscape, in the inline preview and in the floating window alike.
    private func followDeviceRotation(of device: AVCaptureDevice) {
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewView.previewLayer)
        rotationCoordinator = coordinator
        rotationObserver = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor [weak self] in self?.apply(rotation: angle) }
        }
    }

    private func apply(rotation angle: CGFloat) {
        guard let connection = previewView.previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
        isLandscape = angle == 0 || angle == 180
        applyWindowSize()
    }

    /// Host the preview inline on Home; also the view PiP animates from (called by CameraPreview).
    func attachInline(host: UIView) {
        inlineHost = host
        if !isPiPActive { move(previewView, into: host) }
        if host.window != nil { attachPiP(sourceView: host) }
    }

    private func attachPiP(sourceView: UIView) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        if pipController != nil, pipSourceView === sourceView { return }
        pipController?.stopPictureInPicture()
        let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: sourceView, contentViewController: pipVC)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        // Without multitasking camera access (iPhone without Apple's entitlement) the camera stops in the
        // background and the floating window would be black, so only float where the camera keeps running.
        pip.canStartPictureInPictureAutomaticallyFromInline = keepsRunningInBackground
        pipController = pip
        pipSourceView = sourceView
        possibleObserver = pip.observe(\.isPictureInPicturePossible, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.startFloatingIfWanted() }
        }
        startFloatingIfWanted()
    }

    func detachPiP() {
        possibleObserver?.invalidate(); possibleObserver = nil
        pipController?.stopPictureInPicture(); pipController = nil; pipSourceView = nil
    }

    /// Float the camera now (a recording started) instead of waiting for the app to be backgrounded:
    /// with windowed multitasking another app can cover RegisterS without backgrounding it, and the
    /// automatic start from inline never fires, so the camera would just disappear from the video.
    func showFloating() { wantsFloating = true; startFloatingIfWanted() }

    func hideFloating() {
        wantsFloating = false
        if pipController?.isPictureInPictureActive == true { pipController?.stopPictureInPicture() }
    }

    private func startFloatingIfWanted() {
        guard wantsFloating, enabled, keepsRunningInBackground, let pip = pipController, !pip.isPictureInPictureActive else { return }
        DebugLog.append("camera", "pip start requested possible=\(pip.isPictureInPicturePossible)")
        if pip.isPictureInPicturePossible { pip.startPictureInPicture() } // else retried by possibleObserver
    }

    func stop() {
        wantsFloating = false
        detachPiP()
        rotationObserver?.invalidate()
        rotationObserver = nil
        rotationCoordinator = nil
        move(previewView, into: pipVC.view)
        inlineHost = nil
        sessionQueue.async { [session] in
            session.stopRunning()
            session.beginConfiguration()
            for i in session.inputs { session.removeInput(i) }
            session.commitConfiguration()
        }
        enabled = false
    }

    /// Pin the preview to whichever container currently shows it, so it fills the inline
    /// frame on Home and the floating window in PiP without any frame math.
    private func move(_ view: UIView, into parent: UIView) {
        guard view.superview !== parent else { return }
        view.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            view.topAnchor.constraint(equalTo: parent.topAnchor),
            view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
    }

    private func showInline() { if let host = inlineHost { move(previewView, into: host) } }

    /// Synchronous on purpose: AVKit takes the content view right after this call, so the preview
    /// has to be inside it already or the floating window shows the empty black content view.
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            move(previewView, into: pipVC.view)
            pipVC.view.layoutIfNeeded()
            DebugLog.append("camera", "pip will start")
        }
    }
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isPiPActive = true; DebugLog.append("camera", "pip started") }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isPiPActive = false; self.showInline(); DebugLog.append("camera", "pip stopped") }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in
            self.isPiPActive = false
            self.showInline()
            DebugLog.append("camera", "pip failed: \(error.localizedDescription)")
        }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        Task { @MainActor in self.showInline(); completion(true) }
    }
}
