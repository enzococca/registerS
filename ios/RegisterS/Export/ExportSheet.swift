import SwiftUI
// Temporary stub, replaced in Task 11.
struct ExportSheet: View {
    let file: RecordingFile
    let kept: [TimeRange]?
    @ObservedObject var store: RecordingStore
    var body: some View { Text(file.displayName) }
}
