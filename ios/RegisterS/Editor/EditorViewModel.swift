import SwiftUI
import AVFoundation
import Combine

@MainActor
final class EditorViewModel: ObservableObject {
    let file: RecordingFile
    @Published var model: EditModel
    @Published var selection = TimeRange(start: 0, end: 0)
    @Published var currentTime: Double = 0
    @Published var isPlaying = false
    @Published var thumbnails: [PlatformImage] = []
    @Published var aspect: CGFloat = 9.0 / 16.0
    @Published var loadError: String?
    /// Yellow dots placed by hand; while `isMarking` a tap on the video adds one at the current time.
    @Published private(set) var marks: [TapMark] = []
    @Published var isMarking = false
    private enum Edit { case cut, mark }
    private var history: [Edit] = [] // one undo stack for cuts and dots
    let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?
    private var seekTarget: Double?
    private var isSeeking = false
    var duration: Double { model.duration }
    var canUndo: Bool { !history.isEmpty }
    var visibleMarks: [TapMark] { marks.filter { TapMark.appearance(age: currentTime - $0.time) != nil } }

    init(file: RecordingFile) { self.file = file; model = EditModel(duration: 0) }

    func load() async {
        let asset = AVURLAsset(url: file.url)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        model = EditModel(duration: duration)
        selection = TimeRange(start: 0, end: min(5, duration))
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let size = try? await track.load(.naturalSize), let t = try? await track.load(.preferredTransform) {
            let s = size.applying(t)
            if abs(s.height) > 0 { aspect = abs(s.width) / abs(s.height) }
        }
        if FileManager.default.fileExists(atPath: file.micURL.path),
           let built = try? await CompositionBuilder.make(file: file, kept: [TimeRange(start: 0, end: duration)]) {
            player.replaceCurrentItem(with: AVPlayerItem(asset: built.composition))
        } else {
            player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
        }
        addObservers()
        await generateThumbnails(asset: asset, duration: duration)
    }

    private func addObservers() {
        if timeObserver == nil {
            timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { [weak self] t in
                Task { @MainActor in self?.tick(t.seconds) }
            }
        }
        if statusObserver == nil {
            // The video view has its own play button: follow the player, so cuts are skipped from there too.
            statusObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
                let playing = p.timeControlStatus != .paused
                Task { @MainActor in self?.isPlaying = playing }
            }
        }
        if endObserver == nil {
            endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isPlaying = false }
            }
        }
    }

    private func generateThumbnails(asset: AVAsset, duration: Double) async {
        guard duration > 0 else { return }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 200, height: 200)
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        let count = 16
        let times = (0..<count).map { CMTime(seconds: duration * (Double($0) + 0.5) / Double(count), preferredTimescale: 600) }
        var out: [PlatformImage] = []
        for await r in gen.images(for: times) {
            if let cg = try? r.image { out.append(PlatformImage(cg: cg)) }
        }
        thumbnails = out
    }

    private func tick(_ t: Double) {
        guard !isSeeking else { return } // the playhead already shows the seek target
        currentTime = t
        guard player.timeControlStatus != .paused, model.isRemoved(t) else { return }
        if let next = model.nextKeptStart(after: t) { seek(next) }
        else { player.pause(); isPlaying = false; seek(model.duration) }
    }

    func togglePlay() {
        if isPlaying { player.pause(); isPlaying = false; return }
        if currentTime >= duration - 0.05 { seek(0) }
        if model.isRemoved(currentTime) { seek(model.nextKeptStart(after: currentTime) ?? 0) }
        player.play(); isPlaying = true
    }

    func seek(_ t: Double) {
        let c = min(max(0, t), duration)
        currentTime = c
        seekTarget = c
        if !isSeeking { chaseSeek() }
    }

    /// One precise seek at a time: while dragging, requests arrive faster than the player lands them,
    /// so only the latest target is chased once the seek in flight completes.
    private func chaseSeek() {
        guard let target = seekTarget else { isSeeking = false; return }
        seekTarget = nil
        isSeeking = true
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.chaseSeek() }
        }
    }

    /// Show the frame under a selection handle while it is dragged, so the cut point is visible.
    func previewCut(at t: Double) {
        if isPlaying { player.pause() }
        seek(t)
    }

    func markSelectionStart() {
        selection.start = min(currentTime, duration - 0.2)
        if selection.end < selection.start + 0.2 { selection.end = min(duration, selection.start + 0.2) }
    }
    func markSelectionEnd() {
        selection.end = max(currentTime, 0.2)
        if selection.start > selection.end - 0.2 { selection.start = max(0, selection.end - 0.2) }
    }

    func addMark(x: Double, y: Double) {
        if isPlaying { player.pause() }
        marks.append(TapMark(time: currentTime, x: min(max(x, 0), 1), y: min(max(y, 0), 1)))
        history.append(.mark)
    }

    func removeSelection() {
        let before = model
        model.remove(selection)
        if model != before { history.append(.cut) }
        let next = selection.end
        selection = TimeRange(start: next, end: min(duration, next + 5))
        if selection.duration < 0.2 { selection = TimeRange(start: 0, end: min(5, duration)) }
        seek(model.nextKeptStart(after: next) ?? next)
    }

    func undo() {
        switch history.popLast() {
        case .cut: model.undo()
        case .mark: _ = marks.popLast()
        case nil: break
        }
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        statusObserver?.invalidate()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }
}
