import SwiftUI

struct RecordingRow: View {
    let file: RecordingFile
    @ObservedObject var store: RecordingStore
    @State private var info: RecordingInfo?

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.15))
                if let t = info?.thumbnail {
                    Image(platformImage: t).resizable().scaledToFill()
                } else {
                    Image(systemName: "film").foregroundStyle(.secondary)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(file.displayName).font(.body)
                HStack(spacing: 6) {
                    Text(info.map { Self.format(duration: $0.duration) } ?? "--:--")
                    Text("·")
                    Text(info.map { Self.format(bytes: $0.fileSize) } ?? "")
                    if file.isExport {
                        Text(String(localized: "export"))
                            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15)).clipShape(Capsule())
                    }
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .task(id: file.id) { info = await store.info(for: file) }
    }

    static func format(duration: Double) -> String {
        let s = Int(duration.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    static func format(bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
