import ReplayKit

class SampleHandler: RPBroadcastSampleHandler {
    private var writer: ScreenWriter?
    private var base = ""
    private var counts = [RPSampleBufferType: Int]()

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        base = RecordingFile.newBaseName()
        writer = ScreenWriter(url: RecordingFile.videoURL(base: base))
        let d = AppGroup.defaults
        d.set(true, forKey: AppGroup.Key.isRecording)
        d.set(base, forKey: AppGroup.Key.currentFile)
        d.set(false, forKey: AppGroup.Key.stopRequested)
        d.set(Date().timeIntervalSince1970, forKey: AppGroup.Key.screenStart)
        AppGroup.post(AppGroup.Notification.recordingStarted)
        DebugLog.append("ext", "broadcastStarted base=\(base)")
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, Unmanaged.passUnretained(self).toOpaque(), { _, observer, _, _, _ in
            guard let observer else { return }
            Unmanaged<SampleHandler>.fromOpaque(observer).takeUnretainedValue().stopFromApp()
        }, AppGroup.Notification.stopRequested as CFString, nil, .deliverImmediately)
    }

    private func stopFromApp() {
        let err = NSError(domain: "RegisterS", code: 0,
                          userInfo: [NSLocalizedDescriptionKey: String(localized: "Video salvato in RegisterS")])
        finishBroadcastWithError(err) // ends the session; broadcastFinished follows
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        counts[sampleBufferType, default: 0] += 1
        if counts[sampleBufferType] == 1 {
            let fd = CMSampleBufferGetFormatDescription(sampleBuffer)
            let asbd = fd.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }
            DebugLog.append("ext", "first \(sampleBufferType.rawValue) buffer: \(asbd.map { "\($0.mSampleRate)Hz ch=\($0.mChannelsPerFrame) fmt=\($0.mFormatID) flags=\($0.mFormatFlags)" } ?? "video")")
        }
        switch sampleBufferType {
        case .video: writer?.append(video: sampleBuffer)
        case .audioApp: writer?.append(appAudio: sampleBuffer)
        case .audioMic: break // the microphone is recorded by the app
        @unknown default: break
        }
    }

    override func broadcastFinished() {
        let sem = DispatchSemaphore(value: 0)
        writer?.finish { sem.signal() }
        _ = sem.wait(timeout: .now() + 5)
        DebugLog.append("ext", "broadcastFinished counts=\(counts.map { "\($0.key.rawValue):\($0.value)" }) frames=\(writer?.frameCount ?? 0) audioAppended=\(writer?.audioCount ?? 0) audioDropped=\(writer?.audioDropped ?? 0) status=\(writer?.statusDescription ?? "nil")")
        if (writer?.frameCount ?? 0) == 0 { try? FileManager.default.removeItem(at: RecordingFile.videoURL(base: base)) }
        AppGroup.defaults.set(false, forKey: AppGroup.Key.isRecording)
        AppGroup.post(AppGroup.Notification.recordingStopped)
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }
}
