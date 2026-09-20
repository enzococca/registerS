import AVFoundation

/// Re-encodes the kept segments of a recording (video scaled per preset, all audio tracks mixed to one AAC track).
final class Exporter {
    private let file: RecordingFile
    private let kept: [TimeRange]
    private let marks: [TapMark]
    private let preset: ExportPreset
    private var cancelled = false
    private var continuation: AsyncStream<Double>.Continuation?
    let progress: AsyncStream<Double>

    init(file: RecordingFile, kept: [TimeRange], marks: [TapMark] = [], preset: ExportPreset) {
        self.file = file; self.kept = kept; self.marks = marks; self.preset = preset
        var c: AsyncStream<Double>.Continuation?
        progress = AsyncStream { c = $0 }
        continuation = c
    }

    func cancel() { cancelled = true }

    func run() async throws -> URL {
        let built = try await CompositionBuilder.make(file: file, kept: kept)
        let comp = built.composition
        let natural = built.naturalSize
        let total = try await comp.load(.duration).seconds
        guard total > 0 else { throw NSError(domain: "Export", code: 0, userInfo: [NSLocalizedDescriptionKey: String(localized: "Niente da esportare")]) }
        let outSize = preset.outputSize(for: natural)
        guard let vTrack = try await comp.loadTracks(withMediaType: .video).first else { throw NSError(domain: "Export", code: 1) }
        let srcBitrate = Int((try? await vTrack.load(.estimatedDataRate)) ?? 0)
        let bitrate = preset.bitrate(for: natural, sourceBitrate: srcBitrate)
        let outURL = RecordingFile.exportURL(base: file.base)
        try? FileManager.default.removeItem(at: outURL)

        // Reader
        let reader = try AVAssetReader(asset: comp)
        let vc = AVMutableVideoComposition()
        vc.renderSize = outSize
        vc.frameDuration = CMTime(value: 1, timescale: 30)
        let instr = AVMutableVideoCompositionInstruction()
        instr.timeRange = CMTimeRange(start: .zero, duration: comp.duration)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: vTrack)
        let k = outSize.width / natural.width
        let pt = try await vTrack.load(.preferredTransform)
        layer.setTransform(pt.concatenating(CGAffineTransform(scaleX: k, y: k)), at: .zero)
        instr.layerInstructions = [layer]
        vc.instructions = [instr]
        let vOut = AVAssetReaderVideoCompositionOutput(videoTracks: [vTrack], videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        vOut.videoComposition = vc
        // Yellow dots: their times move with the cuts, and the ones that fell in a removed part are dropped.
        let dots = marks.compactMap { m in kept.exportedTime(ofSource: m.time).map { (start: $0, mark: m) } }
        vOut.alwaysCopiesSampleData = !dots.isEmpty // the dots are drawn on the frames themselves
        let stamp: ((CMSampleBuffer) -> Void)? = dots.isEmpty ? nil : { sb in
            guard let frame = CMSampleBufferGetImageBuffer(sb) else { return }
            let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
            let visible = dots.filter { TapMark.appearance(age: t - $0.start) != nil }.map { (mark: $0.mark, age: t - $0.start) }
            if !visible.isEmpty { TapMarkRenderer.draw(visible, into: frame) }
        }
        reader.add(vOut)
        let aTracks = try await comp.loadTracks(withMediaType: .audio)
        var aOut: AVAssetReaderAudioMixOutput?
        if !aTracks.isEmpty {
            let o = AVAssetReaderAudioMixOutput(audioTracks: aTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
            o.alwaysCopiesSampleData = false
            reader.add(o); aOut = o
        }

        // Writer
        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(outSize.width), AVVideoHeightKey: Int(outSize.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                              AVVideoMaxKeyFrameIntervalDurationKey: 2]])
        vIn.expectsMediaDataInRealTime = false
        writer.add(vIn)
        var aIn: AVAssetWriterInput?
        if aOut != nil {
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100, AVEncoderBitRateKey: 128_000])
            i.expectsMediaDataInRealTime = false
            writer.add(i); aIn = i
        }
        guard reader.startReading() else { throw reader.error ?? NSError(domain: "Export", code: 2) }
        guard writer.startWriting() else { throw writer.error ?? NSError(domain: "Export", code: 3) }
        writer.startSession(atSourceTime: .zero)

        try await withThrowingTaskGroup(of: Void.self) { g in
            g.addTask { try await self.pump(vOut, into: vIn, total: total, report: true, process: stamp) }
            if let aOut, let aIn { g.addTask { try await self.pump(aOut, into: aIn, total: total, report: false) } }
            try await g.waitForAll()
        }
        if cancelled {
            reader.cancelReading(); writer.cancelWriting()
            try? FileManager.default.removeItem(at: outURL)
            throw CancellationError()
        }
        if reader.status == .failed { writer.cancelWriting(); throw reader.error ?? NSError(domain: "Export", code: 4) }
        await writer.finishWriting()
        if writer.status == .failed { throw writer.error ?? NSError(domain: "Export", code: 5) }
        continuation?.yield(1); continuation?.finish()
        return outURL
    }

    private func pump(_ out: AVAssetReaderOutput, into input: AVAssetWriterInput, total: Double, report: Bool,
                      process: ((CMSampleBuffer) -> Void)? = nil) async throws {
        let q = DispatchQueue(label: "com.enzo.registers.export." + (report ? "video" : "audio"))
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            var done = false
            input.requestMediaDataWhenReady(on: q) { [self] in
                guard !done else { return }
                while input.isReadyForMoreMediaData {
                    if cancelled { done = true; input.markAsFinished(); c.resume(); return }
                    guard let sb = out.copyNextSampleBuffer() else { done = true; input.markAsFinished(); c.resume(); return }
                    if report, total > 0 {
                        continuation?.yield(min(0.99, CMSampleBufferGetPresentationTimeStamp(sb).seconds / total))
                    }
                    process?(sb)
                    if !input.append(sb) {
                        done = true; input.markAsFinished()
                        c.resume(throwing: NSError(domain: "Export", code: 6, userInfo: [NSLocalizedDescriptionKey: String(localized: "Scrittura fallita")]))
                        return
                    }
                }
            }
        }
    }
}
