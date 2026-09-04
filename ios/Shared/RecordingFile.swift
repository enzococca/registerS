import Foundation

struct RecordingFile: Identifiable, Hashable {
    let url: URL
    var id: String { url.lastPathComponent }
    var base: String { url.deletingPathExtension().lastPathComponent }
    var isExport: Bool { base.contains("-export-") }
    var micURL: URL { url.deletingLastPathComponent().appendingPathComponent(base + "-mic.m4a") }
    var sidecarURL: URL { url.deletingLastPathComponent().appendingPathComponent(base + ".json") }
    var createdAt: Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
    }
    var displayName: String {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        return f.string(from: createdAt)
    }
    static let nameFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()
    static func newBaseName(date: Date = Date()) -> String { nameFormatter.string(from: date) }
    static func videoURL(base: String) -> URL { AppGroup.recordingsURL.appendingPathComponent(base + ".mp4") }
    static func exportURL(base: String, date: Date = Date()) -> URL {
        let f = DateFormatter(); f.dateFormat = "HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        let cleanBase = base.components(separatedBy: "-export-").first ?? base
        return AppGroup.recordingsURL.appendingPathComponent("\(cleanBase)-export-\(f.string(from: date)).mp4")
    }
}

/// Timing metadata written by the app next to a recording.
struct RecordingSidecar: Codable {
    var micStart: Double?
    var screenStart: Double?
    var micOffset: Double? { guard let m = micStart, let s = screenStart else { return nil }; return s - m }
    static func load(for f: RecordingFile) -> RecordingSidecar? {
        guard let d = try? Data(contentsOf: f.sidecarURL) else { return nil }
        return try? JSONDecoder().decode(RecordingSidecar.self, from: d)
    }
    func save(for f: RecordingFile) { try? JSONEncoder().encode(self).write(to: f.sidecarURL, options: .atomic) }
}
