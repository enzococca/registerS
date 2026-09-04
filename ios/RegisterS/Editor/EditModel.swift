import Foundation

struct TimeRange: Equatable, Codable {
    var start: Double
    var end: Double
    var duration: Double { end - start }
}

/// Removed ranges → kept segments. Pure value type shared by preview and export.
struct EditModel: Equatable {
    static let minSegment = 0.1
    let duration: Double
    private(set) var removed: [TimeRange] = []

    init(duration: Double) { self.duration = max(0, duration) }

    mutating func remove(_ r: TimeRange) {
        let s = max(0, min(r.start, duration)), e = max(0, min(r.end, duration))
        guard e > s else { return }
        removed.append(TimeRange(start: s, end: e))
    }

    mutating func undo() { _ = removed.popLast() }
    var canUndo: Bool { !removed.isEmpty }

    var mergedRemoved: [TimeRange] {
        var out: [TimeRange] = []
        for r in removed.sorted(by: { $0.start < $1.start }) {
            if let last = out.last, r.start <= last.end {
                out[out.count - 1].end = max(last.end, r.end)
            } else { out.append(r) }
        }
        return out
    }

    var kept: [TimeRange] {
        var out: [TimeRange] = []; var cursor = 0.0
        for r in mergedRemoved {
            if r.start - cursor >= Self.minSegment { out.append(TimeRange(start: cursor, end: r.start)) }
            cursor = r.end
        }
        if duration - cursor >= Self.minSegment { out.append(TimeRange(start: cursor, end: duration)) }
        return out
    }

    var keptDuration: Double { kept.reduce(0) { $0 + $1.duration } }

    func isRemoved(_ t: Double) -> Bool { mergedRemoved.contains { t >= $0.start && t < $0.end } }

    /// Start of the first kept segment at or after `t`, nil if none.
    func nextKeptStart(after t: Double) -> Double? {
        if !isRemoved(t) { return t }
        return kept.first { $0.start > t }?.start
    }
}
