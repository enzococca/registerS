import SwiftUI
import ReplayKit
import AVFoundation

/// App-side controller: presents the system broadcast picker, mirrors the extension's
/// state (via screen capture status + Darwin notifications) and records the mic.
@MainActor
final class BroadcastController: ObservableObject {
    @Published private(set) var isRecording = false
    @Published var micEnabled: Bool { didSet { AppGroup.defaults.set(micEnabled, forKey: AppGroup.Key.micEnabled) } }
    @Published var lastError: String?
    var onRecordingFinished: (() -> Void)?

    private let mic = MicRecorder()
    private var micStart: Date?
    private var micBase: String?      // set once the extension told us its file name
    private var pendingMic = false    // mic running, extension not started yet
    private var observers: [NSObjectProtocol] = []

    init() {
        micEnabled = AppGroup.defaults.bool(forKey: AppGroup.Key.micEnabled)
        isRecording = Self.screenIsCaptured
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        })
        observers.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.appBecameActive() }
        })
        observeDarwin(AppGroup.Notification.recordingStarted) { [weak self] in Task { @MainActor in self?.extensionStarted() } }
        observeDarwin(AppGroup.Notification.recordingStopped) { [weak self] in Task { @MainActor in self?.sync() } }
    }

    static var screenIsCaptured: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.contains { $0.screen.isCaptured }
    }

    static func makePickerView() -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.preferredExtension = "com.enzo.registers.broadcast"
        v.showsMicrophoneButton = false
        return v
    }

    /// Presents the system picker by pressing its hidden button; starts the mic first if enabled.
    func startRecording(using picker: RPSystemBroadcastPickerView) {
        lastError = nil
        if micEnabled && !mic.isRecording {
            let tempURL = RecordingFile(url: RecordingFile.videoURL(base: RecordingFile.newBaseName())).micURL
            do { micStart = try mic.start(url: tempURL); pendingMic = true }
            catch { lastError = error.localizedDescription; pendingMic = false; DebugLog.append("app", "mic start failed: \(error)") }
        }
        for case let b as UIButton in picker.subviews { b.sendActions(for: .touchUpInside) }
    }

    func stopRecording() {
        AppGroup.defaults.set(true, forKey: AppGroup.Key.stopRequested)
        AppGroup.post(AppGroup.Notification.stopRequested)
    }

    func requestMicPermission() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    // MARK: - internal

    private func extensionStarted() {
        DebugLog.append("app", "extensionStarted pendingMic=\(pendingMic) micRecording=\(mic.isRecording) currentFile=\(AppGroup.defaults.string(forKey: AppGroup.Key.currentFile) ?? "nil") appState=\(UIApplication.shared.applicationState.rawValue)")
        guard let base = AppGroup.defaults.string(forKey: AppGroup.Key.currentFile) else { return }
        if pendingMic, mic.isRecording, let from = mic.url, let micStart {
            let file = RecordingFile(url: RecordingFile.videoURL(base: base))
            if from != file.micURL {
                try? FileManager.default.removeItem(at: file.micURL)
                try? FileManager.default.moveItem(at: from, to: file.micURL) // recorder keeps writing to the moved inode
            }
            let screenStart = AppGroup.defaults.double(forKey: AppGroup.Key.screenStart)
            RecordingSidecar(micStart: micStart.timeIntervalSince1970, screenStart: screenStart).save(for: file)
            micBase = base
            DebugLog.append("app", "mic relocated to \(file.micURL.lastPathComponent) offset=\(screenStart - micStart.timeIntervalSince1970)")
        }
        pendingMic = false
        sync()
    }

    private func appBecameActive() {
        sync()
        guard pendingMic else { return }
        // The picker sheet was dismissed. If no broadcast starts within the 3 s countdown (+ margin), the user cancelled.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let self, self.pendingMic, !self.isRecording, !AppGroup.defaults.bool(forKey: AppGroup.Key.isRecording) else { return }
            self.mic.discard(); self.pendingMic = false; self.micStart = nil
        }
    }

    private func sync() {
        let captured = Self.screenIsCaptured || AppGroup.defaults.bool(forKey: AppGroup.Key.isRecording)
        if isRecording != captured { DebugLog.append("app", "sync captured=\(captured) screen=\(Self.screenIsCaptured) micRecording=\(mic.isRecording) micBase=\(micBase ?? "nil")") }
        if isRecording && !captured {
            if mic.isRecording { mic.stop() }
            micBase = nil; micStart = nil; pendingMic = false
            onRecordingFinished?()
        }
        if isRecording != captured { isRecording = captured }
    }

    private func observeDarwin(_ name: String, _ handler: @escaping () -> Void) {
        let box = Unmanaged.passRetained(DarwinBox(handler)).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), box, { _, observer, _, _, _ in
            guard let observer else { return }
            Unmanaged<DarwinBox>.fromOpaque(observer).takeUnretainedValue().handler()
        }, name as CFString, nil, .deliverImmediately)
    }
}

final class DarwinBox { let handler: () -> Void; init(_ h: @escaping () -> Void) { handler = h } }
