import AVFoundation
import CoreImage
import ReplayKit

/// Writes ReplayKit sample buffers to an MP4. Locks the canvas to the first frame's
/// upright orientation; later frames with a different orientation are rotated and letterboxed.
final class ScreenWriter {
    static let maxLongEdge = 2800   // above this we scale down (no current device reaches it)
    private let url: URL
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var audioInput: AVAssetWriterInput?
    private var canvas: CGSize = .zero
    private var pool: CVPixelBufferPool?
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let queue = DispatchQueue(label: "com.enzo.registers.screenwriter")
    private(set) var isStarted = false
    private var lastVideoPTS = CMTime.invalid
    private(set) var frameCount = 0
    private(set) var audioCount = 0
    private(set) var audioDropped = 0
    var statusDescription: String { guard let w = writer else { return "no writer" }; return "\(w.status.rawValue) \(w.error?.localizedDescription ?? "")" }

    init(url: URL) { self.url = url }

    private func setup(firstBuffer sb: CMSampleBuffer) throws {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let bufSize = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
        let upright = OrientationMath.uprightSize(buffer: bufSize, orientation: Self.orientation(of: sb))
        canvas = OrientationMath.canvasSize(upright: upright, maxLongEdge: Self.maxLongEdge)
        try? FileManager.default.removeItem(at: url)
        let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
        w.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        let pixels = Int(canvas.width * canvas.height)
        let bitrate = min(14_000_000, max(6_000_000, pixels * 3))
        let vSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(canvas.width), AVVideoHeightKey: Int(canvas.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                AVVideoAllowFrameReorderingKey: false,
                AVVideoExpectedSourceFrameRateKey: 30]]
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: vSettings)
        vi.expectsMediaDataInRealTime = true
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(canvas.width),
            kCVPixelBufferHeightKey as String: Int(canvas.height)])
        let aSettings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2,
                                        AVSampleRateKey: 44100, AVEncoderBitRateKey: 128_000]
        let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
        ai.expectsMediaDataInRealTime = true
        for i in [vi, ai] where w.canAdd(i) { w.add(i) }
        guard w.startWriting() else { DebugLog.append("writer", "startWriting failed: \(w.error?.localizedDescription ?? "?")"); throw w.error ?? NSError(domain: "ScreenWriter", code: 1) }
        DebugLog.append("writer", "started canvas=\(Int(canvas.width))x\(Int(canvas.height)) bitrate=\(bitrate)")
        w.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sb))
        writer = w; videoInput = vi; adaptor = ad; audioInput = ai
        pool = ad.pixelBufferPool
        isStarted = true
    }

    static func orientation(of sb: CMSampleBuffer) -> CGImagePropertyOrientation {
        if let n = CMGetAttachment(sb, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
           let o = CGImagePropertyOrientation(rawValue: n.uint32Value) { return o }
        return .up
    }

    func append(video sb: CMSampleBuffer) {
        queue.sync {
            if !isStarted { try? setup(firstBuffer: sb) }
            guard let vi = videoInput, vi.isReadyForMoreMediaData, let ad = adaptor,
                  let pb = CMSampleBufferGetImageBuffer(sb) else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sb)
            guard !lastVideoPTS.isValid || pts > lastVideoPTS else { return }
            lastVideoPTS = pts
            let o = Self.orientation(of: sb)
            let bufSize = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
            if !OrientationMath.needsRender(buffer: bufSize, orientation: o, canvas: canvas) {
                if ad.append(pb, withPresentationTime: pts) { frameCount += 1 }
                return
            }
            guard let pool, let out = Self.makeBuffer(pool) else { return }
            let img = CIImage(cvPixelBuffer: pb).oriented(o)
            let t = OrientationMath.fitTransform(source: img.extent.size, canvas: canvas)
            let placed = img.transformed(by: t.translatedBy(x: -img.extent.origin.x, y: -img.extent.origin.y))
            ciContext.render(placed, to: out, bounds: CGRect(origin: .zero, size: canvas), colorSpace: CGColorSpaceCreateDeviceRGB())
            if ad.append(out, withPresentationTime: pts) { frameCount += 1 }
        }
    }

    private static func makeBuffer(_ pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        if let pb {
            CVPixelBufferLockBaseAddress(pb, [])
            memset(CVPixelBufferGetBaseAddress(pb), 0, CVPixelBufferGetDataSize(pb))
            CVPixelBufferUnlockBaseAddress(pb, [])
        }
        return pb
    }

    func append(appAudio sb: CMSampleBuffer) {
        queue.sync {
            guard isStarted, let ai = audioInput, ai.isReadyForMoreMediaData else { audioDropped += 1; return }
            if ai.append(sb) { audioCount += 1 } else { audioDropped += 1; if audioDropped == 1 { DebugLog.append("writer", "audio append failed: \(writer?.error?.localizedDescription ?? "?")") } }
        }
    }

    func finish(completion: @escaping () -> Void) {
        queue.sync {
            guard let w = writer, w.status == .writing else { completion(); return }
            videoInput?.markAsFinished(); audioInput?.markAsFinished()
            w.finishWriting(completionHandler: completion)
        }
    }
}
