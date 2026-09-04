import XCTest
import AVFoundation
@testable import RegisterS

/// End-to-end export test on a synthetic 4 s clip (video + silent audio).
final class ExporterTests: XCTestCase {
    private var srcURL: URL!

    override func setUp() async throws {
        srcURL = AppGroup.recordingsURL.appendingPathComponent("19990101-000000.mp4")
        try? FileManager.default.removeItem(at: srcURL)
        try await Self.makeClip(url: srcURL, seconds: 4, size: CGSize(width: 640, height: 480))
    }

    override func tearDown() {
        let fm = FileManager.default
        for u in (try? fm.contentsOfDirectory(at: AppGroup.recordingsURL, includingPropertiesForKeys: nil)) ?? []
            where u.lastPathComponent.hasPrefix("19990101") { try? fm.removeItem(at: u) }
    }

    func testExportKeepsOnlySegmentsAndScales() async throws {
        let file = RecordingFile(url: srcURL)
        let ex = Exporter(file: file, kept: [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 3)], preset: .small)
        let out = try await ex.run()
        let asset = AVURLAsset(url: out)
        let d = try await asset.load(.duration).seconds
        XCTAssertEqual(d, 2, accuracy: 0.15)
        let v = try await asset.loadTracks(withMediaType: .video).first
        let size = try await v!.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 640, height: 480)) // no upscale
        let a = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(a.count, 1)
        XCTAssertTrue(RecordingFile(url: out).isExport)
    }

    func testMediumScalesDown() async throws {
        let big = AppGroup.recordingsURL.appendingPathComponent("19990101-000001.mp4")
        try await Self.makeClip(url: big, seconds: 1, size: CGSize(width: 1600, height: 900))
        let ex = Exporter(file: RecordingFile(url: big), kept: [TimeRange(start: 0, end: 1)], preset: .medium)
        let out = try await ex.run()
        let v = try await AVURLAsset(url: out).loadTracks(withMediaType: .video).first
        let size = try await v!.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1280, height: 720))
    }

    // MARK: - audio level

    static func rms(of url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url)
        guard let t = try await asset.loadTracks(withMediaType: .audio).first else { return -1 }
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: t, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
        reader.add(out); reader.startReading()
        var sum = 0.0, n = 0
        while let sb = out.copyNextSampleBuffer() {
            guard let bb = CMSampleBufferGetDataBuffer(sb) else { continue }
            var len = 0; var ptr: UnsafeMutablePointer<Int8>?
            CMBlockBufferGetDataPointer(bb, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &len, dataPointerOut: &ptr)
            guard let p = ptr else { continue }
            p.withMemoryRebound(to: Int16.self, capacity: len / 2) { s in for k in 0..<(len / 2) { let v = Double(s[k]); sum += v * v; n += 1 } }
        }
        return n > 0 ? (sum / Double(n)).squareRoot() : 0
    }

    func testExportKeepsAppAudioLevel() async throws {
        let src = try await Self.rms(of: srcURL)
        XCTAssertGreaterThan(src, 3000, "synthetic source tone missing")
        let out = try await Exporter(file: RecordingFile(url: srcURL), kept: [TimeRange(start: 0, end: 4)], preset: .medium).run()
        let level = try await Self.rms(of: out)
        XCTAssertGreaterThan(level, 3000, "export lost the app audio (rms \(level))")
    }

    func testExportMixesMicFileWhenVideoHasNoAudio() async throws {
        let video = AppGroup.recordingsURL.appendingPathComponent("19990101-000002.mp4")
        try await Self.makeClip(url: video, seconds: 4, size: CGSize(width: 640, height: 480), tone: false, withAudio: false)
        let file = RecordingFile(url: video)
        // mic file: AAC mono with a tone, 6 s, starting 2 s before the screen
        let mic = AppGroup.recordingsURL.appendingPathComponent("19990101-000002-mic.m4a")
        try await Self.makeClip(url: mic, seconds: 6, size: CGSize(width: 64, height: 64), tone: true, withAudio: true, withVideo: false)
        RecordingSidecar(micStart: 100, screenStart: 102).save(for: file)
        let out = try await Exporter(file: file, kept: [TimeRange(start: 0, end: 4)], preset: .medium).run()
        let level = try await Self.rms(of: out)
        XCTAssertGreaterThan(level, 3000, "export lost the mic audio (rms \(level))")
    }

    // MARK: - synthetic clip

    static func makeClip(url: URL, seconds: Int, size: CGSize, tone: Bool = true, withAudio: Bool = true, withVideo: Bool = true) async throws {
        let w = try AVAssetWriter(outputURL: url, fileType: withVideo ? .mp4 : .m4a)
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)])
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height)])
        let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: 44100, AVEncoderBitRateKey: 64_000])
        if withVideo { w.add(vi) }; if withAudio { w.add(ai) }
        XCTAssertTrue(w.startWriting())
        w.startSession(atSourceTime: .zero)
        // Interleave video (10 fps) and silent audio (1024-frame chunks) by timestamp,
        // otherwise AVAssetWriter blocks the leading track waiting for the other.
        let fps = 10
        let totalVideo = withVideo ? seconds * fps : 0
        var asbd = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2,
            mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        var fmt: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &fmt)
        let frames = 1024
        let totalAudio = withAudio ? seconds * 44100 : 0
        var vIdx = 0, aPos = 0
        while vIdx < totalVideo || aPos < totalAudio {
            let vTime = Double(vIdx) / Double(fps), aTime = Double(aPos) / 44100.0
            if vIdx < totalVideo && (aPos >= totalAudio || vTime <= aTime) {
                while !vi.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
                var pb: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, ad.pixelBufferPool!, &pb)
                CVPixelBufferLockBaseAddress(pb!, [])
                memset(CVPixelBufferGetBaseAddress(pb!)!, Int32((vIdx * 13) % 255), CVPixelBufferGetDataSize(pb!))
                CVPixelBufferUnlockBaseAddress(pb!, [])
                ad.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(vIdx), timescale: CMTimeScale(fps)))
                vIdx += 1
            } else {
                while !ai.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
                let n = min(frames, totalAudio - aPos)
                var block: CMBlockBuffer?
                CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: n * 2, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: n * 2, flags: 0, blockBufferOut: &block)
                var samples = [Int16](repeating: 0, count: n)
                if tone { for k in 0..<n { samples[k] = Int16(8000 * sin(2 * Double.pi * 440 * Double(aPos + k) / 44100)) } }
                samples.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: n * 2) }
                var sb: CMSampleBuffer?
                CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: fmt!, sampleCount: n,
                    presentationTimeStamp: CMTime(value: CMTimeValue(aPos), timescale: 44100), packetDescriptions: nil, sampleBufferOut: &sb)
                ai.append(sb!)
                aPos += n
            }
        }
        if withVideo { vi.markAsFinished() }; if withAudio { ai.markAsFinished() }
        await w.finishWriting()
        XCTAssertEqual(w.status, .completed, w.error?.localizedDescription ?? "")
    }
}

extension ExporterTests {
    func testMicTrackIsInsertedIntoComposition() async throws {
        let video = AppGroup.recordingsURL.appendingPathComponent("19990101-000003.mp4")
        try await Self.makeClip(url: video, seconds: 4, size: CGSize(width: 640, height: 480), tone: false, withAudio: false)
        let file = RecordingFile(url: video)
        let mic = AppGroup.recordingsURL.appendingPathComponent("19990101-000003-mic.m4a")
        try await Self.makeClip(url: mic, seconds: 6, size: CGSize(width: 64, height: 64), tone: true, withAudio: true, withVideo: false)
        RecordingSidecar(micStart: 100, screenStart: 102).save(for: file)
        let built = try await CompositionBuilder.make(file: file, kept: [TimeRange(start: 0, end: 4)])
        let audio = built.composition.tracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1)
        XCTAssertEqual(audio.first?.segments.count, 1)
        XCTAssertEqual(audio.first?.timeRange.duration.seconds ?? 0, 4, accuracy: 0.05)
    }
}
