import SwiftUI
// Temporary stub, replaced in Task 10.
struct EditorView: View {
    let file: RecordingFile
    @ObservedObject var store: RecordingStore
    var body: some View { Text(file.displayName) }
}
