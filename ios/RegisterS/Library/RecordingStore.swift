import Foundation
import AVFoundation
import SwiftUI

struct RecordingInfo { var duration: Double; var fileSize: Int64; var thumbnail: PlatformImage? }

@MainActor
final class RecordingStore: ObservableObject {
    @Published private(set) var recordings: [RecordingFile] = []
    private var infoCache: [String: RecordingInfo] = [:]

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: AppGroup.recordingsURL, includingPropertiesForKeys: [.creationDateKey])) ?? []
        cleanupOrphans(urls)
        recordings = urls.filter { $0.pathExtension == "mp4" }
            .map(RecordingFile.init(url:))
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Removes mic/sidecar files whose video no longer exists (cancelled picker, deleted video).
    private func cleanupOrphans(_ urls: [URL]) {
        let bases = Set(urls.filter { $0.pathExtension == "mp4" }.map { $0.deletingPathExtension().lastPathComponent })
        let recording = AppGroup.defaults.bool(forKey: AppGroup.Key.isRecording)
        for u in urls where u.pathExtension != "mp4" {
            let name = u.lastPathComponent
            let base = name.hasSuffix("-mic.m4a") ? String(name.dropLast("-mic.m4a".count)) : u.deletingPathExtension().lastPathComponent
            if !bases.contains(base) && !recording { try? FileManager.default.removeItem(at: u) }
        }
    }

    func delete(_ f: RecordingFile) {
        let fm = FileManager.default
        for u in [f.url, f.micURL, f.sidecarURL] { try? fm.removeItem(at: u) }
        infoCache[f.id] = nil
        reload()
    }

    func hasMic(_ f: RecordingFile) -> Bool { FileManager.default.fileExists(atPath: f.micURL.path) }

    func info(for f: RecordingFile) async -> RecordingInfo {
        if let c = infoCache[f.id] { return c }
        let asset = AVURLAsset(url: f.url)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        let size = (try? f.url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 400, height: 400)
        let cg = try? await gen.image(at: CMTime(seconds: min(0.5, duration / 2), preferredTimescale: 600)).image
        let info = RecordingInfo(duration: duration, fileSize: size, thumbnail: cg.map { PlatformImage(cg: $0) })
        infoCache[f.id] = info
        return info
    }
}
