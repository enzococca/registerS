import SwiftUI
import AVFoundation
import Combine

@MainActor
final class MacHomeViewModel: ObservableObject {
    let store = RecordingStore()
    let recorder = ScreenRecorderMac()
    let camera = CameraWindowController()
    @Published private(set) var isRecording = false
    @Published private(set) var isBusy = false
    @Published var micEnabled: Bool { didSet { UserDefaults.standard.set(micEnabled, forKey: "micEnabled") } }
    @Published private(set) var cameraEnabled = false
    @Published var lastError: String?
    @Published var screenPermissionDenied = false
    @Published var compressFile: RecordingFile?
    @Published var elapsed: TimeInterval = 0
    private var timer: AnyCancellable?
    private var bag = Set<AnyCancellable>()

    init() {
        micEnabled = UserDefaults.standard.bool(forKey: "micEnabled")
        store.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        store.reload()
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
        guard on else { camera.hide(); cameraEnabled = false; recorder.cameraWindowNumber = nil; return }
        Task {
            do { try await camera.show(); cameraEnabled = true; recorder.cameraWindowNumber = camera.windowNumber }
            catch { lastError = error.localizedDescription }
        }
    }

    private func start() {
        guard !isBusy else { return }
        isBusy = true
        Task {
            do {
                try await recorder.start(micEnabled: micEnabled)
                isRecording = true
                elapsed = 0
                timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.elapsed += 1 }
            } catch ScreenRecorderMac.Failure.permissionDenied {
                screenPermissionDenied = true
            } catch {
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
            isRecording = false
            store.reload()
            isBusy = false
        }
    }

    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }
}
