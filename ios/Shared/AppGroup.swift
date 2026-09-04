import Foundation

enum AppGroup {
    static let id = "group.com.enzo.registers"

    static var containerURL: URL {
        #if os(macOS)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("RegisterS", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
        #else
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else {
            fatalError("App Group container missing: \(id)")
        }
        return url
        #endif
    }

    /// Directory where recordings and exports live.
    static var recordingsURL: URL {
        let url = containerURL.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var defaults: UserDefaults {
        #if os(macOS)
        return UserDefaults.standard
        #else
        return UserDefaults(suiteName: id)!
        #endif
    }

    enum Key {
        static let micEnabled = "micEnabled"
        static let isRecording = "isRecording"
        static let stopRequested = "stopRequested"
        static let currentFile = "currentFile"
        static let screenStart = "screenStart"
    }

    /// Darwin notification names (cross-process).
    enum Notification {
        static let recordingStarted = "com.enzo.registers.recordingStarted"
        static let recordingStopped = "com.enzo.registers.recordingStopped"
        static let stopRequested = "com.enzo.registers.stopRequested"
    }

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }
}
