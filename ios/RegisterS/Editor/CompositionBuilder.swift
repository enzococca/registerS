import AVFoundation

/// Builds an AVMutableComposition from the kept segments of a recording,
/// adding the app-recorded microphone track (time-shifted by the sidecar offset) when present.
enum CompositionBuilder {
    static func micRange(for seg: TimeRange, offset: Double, micDuration: Double) -> TimeRange? {
        let s = max(0, seg.start + offset), e = min(micDuration, seg.end + offset)
        return e - s > 0.01 ? TimeRange(start: s, end: e) : nil
    }

    static func make(file: RecordingFile, kept: [TimeRange]) async throws -> (composition: AVMutableComposition, naturalSize: CGSize) {
        let asset = AVURLAsset(url: file.url)
        let comp = AVMutableComposition()
        let vTracks = try await asset.loadTracks(withMediaType: .video)
        let aTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let v = vTracks.first else {
            throw NSError(domain: "Editor", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Nessuna traccia video")])
        }
        let size = try await v.load(.naturalSize)
        let transform = try await v.load(.preferredTransform)
        guard let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "Editor", code: 2)
        }
        cv.preferredTransform = transform
        let ca = aTracks.compactMap { _ in comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }

        // The mic asset must outlive the insertions below: an AVAssetTrack does not retain its asset.
        var micAsset: AVURLAsset?
        var micTrack: AVAssetTrack?; var micDuration = 0.0; var cm: AVMutableCompositionTrack?
        if FileManager.default.fileExists(atPath: file.micURL.path) {
            let m = AVURLAsset(url: file.micURL)
            micAsset = m
            micTrack = try? await m.loadTracks(withMediaType: .audio).first
            micDuration = (try? await m.load(.duration).seconds) ?? 0
            if micTrack != nil { cm = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
        }
        let off = RecordingSidecar.load(for: file)?.micOffset ?? 0

        var cursor = CMTime.zero
        for seg in kept {
            let range = CMTimeRange(start: CMTime(seconds: seg.start, preferredTimescale: 600),
                                    end: CMTime(seconds: seg.end, preferredTimescale: 600))
            try cv.insertTimeRange(range, of: v, at: cursor)
            for (i, t) in aTracks.enumerated() where i < ca.count { try? ca[i].insertTimeRange(range, of: t, at: cursor) }
            if let micTrack, let cm, let mr = micRange(for: seg, offset: off, micDuration: micDuration) {
                // if the mic starts after this segment's start, place it later inside the segment
                let lead = max(0, -(seg.start + off))
                let at = cursor + CMTime(seconds: lead, preferredTimescale: 600)
                let mrange = CMTimeRange(start: CMTime(seconds: mr.start, preferredTimescale: 600),
                                         end: CMTime(seconds: mr.end, preferredTimescale: 600))
                do { try cm.insertTimeRange(mrange, of: micTrack, at: at) }
                catch { DebugLog.append("comp", "mic insert failed: \(error)") }
            }
            cursor = cursor + range.duration
        }
        withExtendedLifetime(micAsset) {}
        let upright = size.applying(transform)
        return (comp, CGSize(width: abs(upright.width), height: abs(upright.height)))
    }
}
