import AVFoundation

/// Records the microphone to an AAC file while the app is in the background (audio background mode).
final class MicRecorder {
    private var recorder: AVAudioRecorder?
    private(set) var url: URL?
    var isRecording: Bool { recorder?.isRecording ?? false }

    func start(url: URL) throws -> Date {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
        try session.setActive(true)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
                                       AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000]
        let r = try AVAudioRecorder(url: url, settings: settings)
        guard r.record() else { throw NSError(domain: "Mic", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Impossibile avviare il microfono")]) }
        recorder = r; self.url = url
        observeInterruptions()
        DebugLog.append("mic", "started \(url.lastPathComponent) session=\(session.category.rawValue) input=\(session.currentRoute.inputs.map { $0.portName })")
        return Date()
    }

    func stop() {
        let size = url.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int } ?? -1
        DebugLog.append("mic", "stop time=\(recorder?.currentTime ?? -1) fileSize=\(size) isRecording=\(recorder?.isRecording ?? false)")
        recorder?.stop(); recorder = nil; url = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private var interruptionObserver: NSObjectProtocol?
    private func observeInterruptions() {
        guard interruptionObserver == nil else { return }
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let reason = n.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt
            DebugLog.append("mic", "interruption type=\(type.map { "\($0.rawValue)" } ?? "?") reason=\(reason ?? 0) recording=\(self?.recorder?.isRecording ?? false) time=\(self?.recorder?.currentTime ?? -1)")
        }
    }

    /// Stops and deletes the file (picker cancelled).
    func discard() {
        let u = url
        stop()
        if let u { try? FileManager.default.removeItem(at: u) }
    }
}
