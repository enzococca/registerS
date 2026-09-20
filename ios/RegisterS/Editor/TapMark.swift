import Foundation
import CoreGraphics
import CoreVideo

/// A yellow dot placed by hand in the editor to show where a finger pressed; burned into the export.
/// (iOS gives an app no touch positions from other apps, so the dots cannot be captured while recording.)
struct TapMark: Identifiable, Equatable {
    static let duration = 0.8
    /// Dot diameter as a fraction of the video's short side.
    static let diameterFraction = 0.075
    let id = UUID()
    /// Source-video time at which the dot appears.
    var time: Double
    /// Position in the upright video, 0…1 from the top-left corner.
    var x: Double
    var y: Double

    /// Opacity and scale `age` seconds after the dot appears: it pops in larger, settles, then fades out.
    static func appearance(age: Double) -> (alpha: Double, scale: Double)? {
        guard age >= 0, age < duration else { return nil }
        let pop = max(0, 1 - age / 0.18)
        let fade = min(1, (duration - age) / 0.3)
        return (fade, 1 + 0.6 * pop)
    }
}

extension Array where Element == TimeRange {
    /// Where source time `t` lands in the video made of these kept segments; nil if that moment was cut away.
    func exportedTime(ofSource t: Double) -> Double? {
        var before = 0.0
        for seg in self {
            if t >= seg.start && t < seg.end { return before + (t - seg.start) }
            before += seg.duration
        }
        return nil
    }
}

enum TapMarkRenderer {
    /// Draws the dots straight into a 32BGRA frame (the export pipeline's pixel format).
    static func draw(_ dots: [(mark: TapMark, age: Double)], into buffer: CVPixelBuffer) {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        guard let base = CVPixelBufferGetBaseAddress(buffer),
              let ctx = CGContext(data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        for d in dots {
            guard let a = TapMark.appearance(age: d.age) else { continue }
            let r = diameter(in: CGSize(width: w, height: h)) / 2 * a.scale
            // The buffer's first row is the top of the picture; CoreGraphics counts y from the bottom.
            let c = CGPoint(x: d.mark.x * Double(w), y: (1 - d.mark.y) * Double(h))
            let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            ctx.setFillColor(red: 1, green: 0.84, blue: 0, alpha: 0.45 * a.alpha)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(red: 1, green: 0.84, blue: 0, alpha: 0.95 * a.alpha)
            ctx.setLineWidth(max(2, r * 0.14))
            ctx.strokeEllipse(in: rect)
        }
    }

    static func diameter(in size: CGSize) -> Double { TapMark.diameterFraction * Double(min(size.width, size.height)) }
}
