import Foundation
import CoreGraphics
import ImageIO

enum OrientationMath {
    static func uprightSize(buffer: CGSize, orientation: CGImagePropertyOrientation) -> CGSize {
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored: return CGSize(width: buffer.height, height: buffer.width)
        default: return buffer
        }
    }
    static func canvasSize(upright: CGSize, maxLongEdge: Int) -> CGSize {
        var w = upright.width, h = upright.height
        let long = max(w, h)
        if long > CGFloat(maxLongEdge) { let k = CGFloat(maxLongEdge) / long; w = (w * k).rounded(); h = (h * k).rounded() }
        func even(_ v: CGFloat) -> CGFloat { let i = Int(v.rounded()); return CGFloat(i - (i % 2)) }
        return CGSize(width: even(w), height: even(h))
    }
    /// Uniform scale-to-fit plus centering (letterbox).
    static func fitTransform(source: CGSize, canvas: CGSize) -> CGAffineTransform {
        let k = min(canvas.width / source.width, canvas.height / source.height)
        let tx = (canvas.width - source.width * k) / 2, ty = (canvas.height - source.height * k) / 2
        return CGAffineTransform(scaleX: k, y: k).concatenating(CGAffineTransform(translationX: tx, y: ty))
    }
    static func needsRender(buffer: CGSize, orientation: CGImagePropertyOrientation, canvas: CGSize) -> Bool {
        !(orientation == .up && buffer == canvas)
    }
}
