import Foundation
#if os(iOS)
import Photos

enum PhotoSaver {
    static var actionTitle: String { String(localized: "Salva in Foto") }
    static var savedTitle: String { String(localized: "Salvato in Foto") }

    static func save(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw NSError(domain: "Photos", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Accesso a Foto non autorizzato")])
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}
#else
import AppKit

/// macOS: copies the export into ~/Movies/RegisterS and reveals it in the Finder.
enum PhotoSaver {
    static var actionTitle: String { String(localized: "Salva in Filmati") }
    static var savedTitle: String { String(localized: "Salvato in Filmati") }

    static func save(_ url: URL) async throws {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("RegisterS", isDirectory: true)
        try FileManager.default.createDirectory(at: movies, withIntermediateDirectories: true)
        let dest = movies.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.copyItem(at: url, to: dest)
        NSWorkspace.shared.activateFileViewerSelecting([dest])
    }
}
#endif
