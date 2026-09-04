import Foundation

/// Append-only diagnostic log in the App Group container (shared by app and extension).
enum DebugLog {
    static var url: URL { AppGroup.containerURL.appendingPathComponent("debug.log") }
    private static let queue = DispatchQueue(label: "com.enzo.registers.debuglog")
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()

    static func append(_ tag: String, _ message: String) {
        let line = "\(fmt.string(from: Date())) [\(tag)] \(message)\n"
        queue.async {
            if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
            else { try? line.write(to: url, atomically: true, encoding: .utf8) }
        }
    }
}
