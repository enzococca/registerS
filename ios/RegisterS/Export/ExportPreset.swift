import Foundation
import CoreGraphics

enum ExportPreset: String, CaseIterable, Identifiable {
    case original, medium, small
    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return String(localized: "Originale")
        case .medium: return String(localized: "Media (720p)")
        case .small: return String(localized: "Piccola (480p)")
        }
    }
    var subtitle: String {
        switch self {
        case .original: return String(localized: "Qualità massima, file grande")
        case .medium: return String(localized: "Buon compromesso")
        case .small: return String(localized: "File molto piccolo")
        }
    }
    var maxLongEdge: Int? { switch self { case .original: nil; case .medium: 1280; case .small: 854 } }
    var videoBitrate: Int? { switch self { case .original: nil; case .medium: 4_000_000; case .small: 1_500_000 } }

    func outputSize(for source: CGSize) -> CGSize {
        var w = source.width, h = source.height
        if let maxEdge = maxLongEdge {
            let long = max(w, h)
            if long > CGFloat(maxEdge) {
                let k = CGFloat(maxEdge) / long
                w = (w * k).rounded(); h = (h * k).rounded()
            }
        }
        func even(_ v: CGFloat) -> CGFloat { let i = Int(v.rounded()); return CGFloat(i - (i % 2)) }
        return CGSize(width: even(w), height: even(h))
    }

    func bitrate(for source: CGSize, sourceBitrate: Int?) -> Int {
        if let b = videoBitrate { return b }
        return max(sourceBitrate ?? 0, 8_000_000)
    }
}
