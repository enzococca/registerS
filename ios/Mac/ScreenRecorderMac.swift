import Foundation
import ScreenCaptureKit
import AVFoundation
import AppKit

/// Records the main display with ScreenCaptureKit; the system writes the MP4 (video + system audio + optional mic).
@MainActor
final class ScreenRecorderMac: NSObject, SCStreamDelegate, SCRecordingOutputDelegate {
    enum Failure: LocalizedError {
        case permissionDenied, noDisplay, notRecording
        var errorDescription: String? {
            switch self {
            case .permissionDenied: return String(localized: "Registrazione schermo non autorizzata")
            case .noDisplay: return String(localized: "Nessuno schermo disponibile")
            case .notRecording: return String(localized: "Registrazione fallita")
            }
        }
    }

    /// Our own windows that stay in the capture even though the app is excluded (camera panel, click dot).
    var keptWindowNumbers: [Int] = []
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private(set) var currentURL: URL?
    private var finish: CheckedContinuation<Void, Error>?
    /// Called when macOS ends the capture on its own (not via `stop()`); the file up to that point is kept.
    var onStoppedBySystem: ((URL) -> Void)?
    private var startedAt: Date?
    private var systemStopURL: URL?
    private var eventObservers: [(NotificationCenter, NSObjectProtocol)] = []

    /// What to record: the whole main display, one window (followed wherever it goes) or a part of the display.
    enum Target {
        case display
        case window(SCWindow)
        /// Display points, top-left origin.
        case area(CGRect)
    }

    /// Windows the user can pick for `.window`: normal, titled, on screen, not ours.
    static func pickableWindows() async throws -> [SCWindow] {
        let content: SCShareableContent
        do { content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) }
        catch { throw Failure.permissionDenied }
        return content.windows.filter {
            $0.windowLayer == 0 && !($0.title ?? "").isEmpty && $0.frame.width >= 120 && $0.frame.height >= 80
                && $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier
        }
    }

    func start(micEnabled: Bool, target: Target = .display) async throws {
        let content: SCShareableContent
        do { content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) }
        catch {
            DebugLog.append("mac", "shareable content failed: \(error)")
            throw Failure.permissionDenied
        }
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else { throw Failure.noDisplay }
        let me = content.applications.first { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let keptWindows = content.windows.filter { keptWindowNumbers.contains(Int($0.windowID)) }
        let filter: SCContentFilter
        if case .window(let window) = target { filter = SCContentFilter(desktopIndependentWindow: window) }
        else if let me { filter = SCContentFilter(display: display, excludingApplications: [me], exceptingWindows: keptWindows) }
        else { filter = SCContentFilter(display: display, excludingWindows: []) }

        let cfg = SCStreamConfiguration()
        let scale = filter.pointPixelScale
        // Size of what is recorded, in points.
        var points = CGSize(width: display.width, height: display.height)
        switch target {
        case .display: break
        case .window(let window): points = window.frame.size
        case .area(let rect):
            let r = rect.intersection(CGRect(origin: .zero, size: points))
            guard r.width >= 2, r.height >= 2 else { throw Failure.noDisplay }
            cfg.sourceRect = r
            points = r.size
        }
        var w = Double(points.width) * Double(scale), h = Double(points.height) * Double(scale)
        let long = max(w, h)
        if long > 2560 { let k = 2560 / long; w *= k; h *= k }
        cfg.width = Int(w.rounded()) & ~1; cfg.height = Int(h.rounded()) & ~1
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        cfg.showsCursor = true
        cfg.capturesAudio = true
        cfg.sampleRate = 48000
        cfg.channelCount = 2
        cfg.captureMicrophone = micEnabled
        cfg.queueDepth = 6

        let url = RecordingFile.videoURL(base: RecordingFile.newBaseName())
        let rc = SCRecordingOutputConfiguration()
        rc.outputURL = url
        rc.outputFileType = .mp4
        rc.videoCodecType = .h264
        let out = SCRecordingOutput(configuration: rc, delegate: self)
        let s = SCStream(filter: filter, configuration: cfg, delegate: self)
        try s.addRecordingOutput(out)
        try await s.startCapture()
        stream = s; output = out; currentURL = url; startedAt = Date()
        observeSystemEvents()
        DebugLog.append("mac", "started \(cfg.width)x\(cfg.height) mic=\(micEnabled) kept=\(keptWindows.count)/\(keptWindowNumbers.count) url=\(url.lastPathComponent)")
    }

    func stop() async throws -> URL {
        guard let s = stream, let out = output, let url = currentURL else { throw Failure.notRecording }
        stream = nil; output = nil; currentURL = nil
        stopObservingSystemEvents()
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            finish = c
            Task {
                do { try await s.stopCapture() }
                catch where (error as NSError).domain == SCStreamErrorDomain && (error as NSError).code == SCStreamError.Code.attemptToStopStreamState.rawValue {
                    // Already stopped by the system: the file is complete, so this is not a failure.
                    DebugLog.append("mac", "stop: stream was already stopped")
                    self.resumeFinish(with: nil)
                } catch { self.resumeFinish(with: error) }
                try? s.removeRecordingOutput(out)
                try? await Task.sleep(for: .seconds(8))
                self.resumeFinish(with: nil) // safety: the delegate normally fires long before
            }
        }
        DebugLog.append("mac", "stopped \(url.lastPathComponent)")
        return url
    }

    private func resumeFinish(with error: Error?) {
        guard let c = finish else { return }
        finish = nil
        if let error { c.resume(throwing: error) } else { c.resume() }
    }

    /// The stream ended without `stop()` (e.g. -3821 "stopped by the system"): drop it and report the
    /// file once the recording output has closed it, so the UI returns to idle instead of failing on Stop.
    private func streamStopped(_ s: SCStream, error: Error) {
        let secs = startedAt.map { Int(Date().timeIntervalSince($0)) } ?? -1
        DebugLog.append("mac", "stream stopped after \(secs)s: \(error) userInfo=\((error as NSError).userInfo)")
        guard finish == nil, s === stream, let url = currentURL else { resumeFinish(with: error); return }
        stream = nil; output = nil; currentURL = nil
        stopObservingSystemEvents()
        systemStopURL = url
        Task { try? await Task.sleep(for: .seconds(3)); self.reportSystemStop() } // in case the output never reports
    }

    /// While recording, note the events that make macOS stop a capture (display sleep, lock, Space or
    /// display changes), so debug.log shows what preceded an unexpected stop.
    private func observeSystemEvents() {
        let ws = NSWorkspace.shared.notificationCenter
        let events: [(NotificationCenter, Notification.Name)] = [
            (ws, NSWorkspace.screensDidSleepNotification), (ws, NSWorkspace.willSleepNotification),
            (ws, NSWorkspace.sessionDidResignActiveNotification), (ws, NSWorkspace.activeSpaceDidChangeNotification),
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
            (DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")),
        ]
        eventObservers = events.map { center, name in
            (center, center.addObserver(forName: name, object: nil, queue: .main) { _ in
                DebugLog.append("mac", "event while recording: \(name.rawValue)")
            })
        }
    }

    private func stopObservingSystemEvents() {
        for (center, token) in eventObservers { center.removeObserver(token) }
        eventObservers = []
    }

    private func reportSystemStop() {
        guard let url = systemStopURL else { return }
        systemStopURL = nil
        onStoppedBySystem?(url)
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.resumeFinish(with: nil); self.reportSystemStop() }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in DebugLog.append("mac", "recording failed: \(error)"); self.resumeFinish(with: error) }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in self.streamStopped(stream, error: error) }
    }
}
