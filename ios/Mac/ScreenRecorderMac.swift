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

    /// Window number of the floating camera panel: kept in the capture even though our app is excluded.
    var cameraWindowNumber: Int?
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private(set) var currentURL: URL?
    private var finish: CheckedContinuation<Void, Error>?

    func start(micEnabled: Bool) async throws {
        let content: SCShareableContent
        do { content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) }
        catch {
            DebugLog.append("mac", "shareable content failed: \(error)")
            throw Failure.permissionDenied
        }
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else { throw Failure.noDisplay }
        let me = content.applications.first { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let cameraWindows = content.windows.filter { cameraWindowNumber != nil && Int($0.windowID) == cameraWindowNumber }
        let filter: SCContentFilter
        if let me { filter = SCContentFilter(display: display, excludingApplications: [me], exceptingWindows: cameraWindows) }
        else { filter = SCContentFilter(display: display, excludingWindows: []) }

        let cfg = SCStreamConfiguration()
        let scale = filter.pointPixelScale
        var w = Double(display.width) * Double(scale), h = Double(display.height) * Double(scale)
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
        stream = s; output = out; currentURL = url
        DebugLog.append("mac", "started \(cfg.width)x\(cfg.height) mic=\(micEnabled) url=\(url.lastPathComponent)")
    }

    func stop() async throws -> URL {
        guard let s = stream, let out = output, let url = currentURL else { throw Failure.notRecording }
        stream = nil; output = nil; currentURL = nil
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            finish = c
            Task {
                do { try await s.stopCapture() } catch { self.resumeFinish(with: error) }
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

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.resumeFinish(with: nil) }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in DebugLog.append("mac", "recording failed: \(error)"); self.resumeFinish(with: error) }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in DebugLog.append("mac", "stream stopped: \(error)"); self.resumeFinish(with: error) }
    }
}
