import SwiftUI
import AVFoundation
import Combine
import ScreenCaptureKit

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
    enum CaptureMode: String, CaseIterable, Identifiable {
        case screen, window, area
        var id: String { rawValue }
        var title: String {
            switch self {
            case .screen: String(localized: "Schermo intero")
            case .window: String(localized: "Finestra")
            case .area: String(localized: "Area")
            }
        }
    }
    @Published var captureMode: CaptureMode { didSet { UserDefaults.standard.set(captureMode.rawValue, forKey: "captureMode") } }
    /// Windows offered in the picker; nil = picker closed.
    @Published var windowChoices: [WindowChoice]?
    struct WindowChoice: Identifiable {
        let window: SCWindow
        var id: CGWindowID { window.windowID }
        var title: String { window.title ?? "" }
        var appName: String { window.owningApplication?.applicationName ?? "" }
        var icon: NSImage? { window.owningApplication.flatMap { NSRunningApplication(processIdentifier: $0.processID)?.icon } }
    }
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
        captureMode = CaptureMode(rawValue: UserDefaults.standard.string(forKey: "captureMode") ?? "") ?? .screen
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
                self.start(.display)
                try? await Task.sleep(for: .seconds(secs))
                if self.isRecording { self.stop() }
            }
        }
        #endif
    }

    /// REC: full screen starts right away, the other two modes first ask what to record.
    func toggleRecord() {
        if isRecording { stop(); return }
        guard !isBusy else { return }
        switch captureMode {
        case .screen: start(.display)
        case .area:
            Task { if let rect = await AreaSelector.pick() { start(.area(rect)) } }
        case .window:
            Task {
                do { windowChoices = try await ScreenRecorderMac.pickableWindows().map(WindowChoice.init) }
                catch { screenPermissionDenied = true }
            }
        }
    }

    func record(_ choice: WindowChoice) {
        windowChoices = nil
        start(.window(choice.window))
    }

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

    private func start(_ target: ScreenRecorderMac.Target) {
        guard !isBusy else { return }
        isBusy = true
        Task {
            do {
                // The dot is its own window: it cannot be in a single-window capture, so it would only be in the way.
                var showClicks = clicksEnabled
                if case .window = target { showClicks = false }
                if showClicks {
                    clicks.show()
                    try? await Task.sleep(for: .milliseconds(200)) // let the window server list the new panel
                }
                recorder.keptWindowNumbers = [cameraEnabled ? camera.windowNumber : nil, showClicks ? clicks.windowNumber : nil].compactMap { $0 }
                try await recorder.start(micEnabled: micEnabled, target: target)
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
