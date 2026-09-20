import SwiftUI
import AVFoundation
import Combine

@MainActor
final class MacHomeViewModel: ObservableObject {
    let store = RecordingStore()
    let recorder = ScreenRecorderMac()
    let camera = CameraWindowController()
    let clicks = ClickHighlighter()
    @Published private(set) var isRecording = false
    @Published private(set) var isBusy = false
    @Published var micEnabled: Bool { didSet { UserDefaults.standard.set(micEnabled, forKey: "micEnabled") } }
    @Published private(set) var cameraEnabled = false
    /// Yellow dot on the mouse, pulsing on clicks, while recording.
    @Published var clicksEnabled: Bool { didSet { UserDefaults.standard.set(clicksEnabled, forKey: "clicksEnabled") } }
    @Published var lastError: String?
    @Published var screenPermissionDenied = false
    @Published var compressFile: RecordingFile?
    @Published var elapsed: TimeInterval = 0
    private var timer: AnyCancellable?
    private var bag = Set<AnyCancellable>()

    init() {
        micEnabled = UserDefaults.standard.bool(forKey: "micEnabled")
        clicksEnabled = UserDefaults.standard.object(forKey: "clicksEnabled") as? Bool ?? true
        store.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        store.reload()
        recorder.onStoppedBySystem = { [weak self] url in self?.recordingEndedBySystem(url) }
        #if DEBUG
        // Debug hook: `-autoRecord <seconds>` starts a recording 2 s after launch and stops it after <seconds>.
        if let i = CommandLine.arguments.firstIndex(of: "-autoRecord"), i + 1 < CommandLine.arguments.count,
           let secs = Double(CommandLine.arguments[i + 1]) {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                self.start()
                try? await Task.sleep(for: .seconds(secs))
                if self.isRecording { self.stop() }
            }
        }
        #endif
    }

    func toggleRecord() { isRecording ? stop() : start() }

    func setMic(_ on: Bool) {
        guard on else { micEnabled = false; return }
        Task {
            if await AVCaptureDevice.requestAccess(for: .audio) { micEnabled = true }
            else { micEnabled = false; lastError = String(localized: "Microfono non autorizzato") }
        }
    }

    func setCamera(_ on: Bool) {
        guard on else { camera.hide(); cameraEnabled = false; return }
        Task {
            do { try await camera.show(); cameraEnabled = true }
            catch { lastError = error.localizedDescription }
        }
    }

    private func start() {
        guard !isBusy else { return }
        isBusy = true
        Task {
            do {
                if clicksEnabled {
                    clicks.show()
                    try? await Task.sleep(for: .milliseconds(200)) // let the window server list the new panel
                }
                recorder.keptWindowNumbers = [cameraEnabled ? camera.windowNumber : nil, clicksEnabled ? clicks.windowNumber : nil].compactMap { $0 }
                try await recorder.start(micEnabled: micEnabled)
                isRecording = true
                elapsed = 0
                timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.elapsed += 1 }
            } catch ScreenRecorderMac.Failure.permissionDenied {
                clicks.hide()
                screenPermissionDenied = true
            } catch {
                clicks.hide()
                lastError = error.localizedDescription
            }
            isBusy = false
        }
    }

    private func stop() {
        guard !isBusy else { return }
        isBusy = true
        Task {
            do { let url = try await recorder.stop(); DebugLog.append("mac", "file ready \(url.path)") } catch { lastError = error.localizedDescription; DebugLog.append("mac", "stop error \(error)") }
            timer?.cancel(); timer = nil
            clicks.hide()
            isRecording = false
            store.reload()
            isBusy = false
        }
    }

    /// macOS ended the capture by itself: go back to idle and list the file instead of erroring on Stop.
    private func recordingEndedBySystem(_ url: URL) {
        timer?.cancel(); timer = nil
        clicks.hide()
        isRecording = false
        store.reload()
        lastError = String(localized: "macOS ha interrotto la registrazione. Il video fino a quel momento è salvato.")
        DebugLog.append("mac", "file ready (stopped by system) \(url.path)")
    }

    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }
}
