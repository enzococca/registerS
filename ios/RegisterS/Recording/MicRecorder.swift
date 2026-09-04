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
        return Date()
    }

    func stop() {
        recorder?.stop(); recorder = nil; url = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Stops and deletes the file (picker cancelled).
    func discard() {
        let u = url
        stop()
        if let u { try? FileManager.default.removeItem(at: u) }
    }
}
