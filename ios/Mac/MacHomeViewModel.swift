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
            do { _ = try await recorder.stop() } catch { lastError = error.localizedDescription }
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
