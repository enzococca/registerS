import SwiftUI
import AVKit

struct EditorView: View {
    let file: RecordingFile
    @ObservedObject var store: RecordingStore
    @StateObject private var vm: EditorViewModel
    @State private var showExport = false

    init(file: RecordingFile, store: RecordingStore) {
        self.file = file
        self.store = store
        _vm = StateObject(wrappedValue: EditorViewModel(file: file))
    }

    var body: some View {
        VStack(spacing: 14) {
            VideoPlayer(player: vm.player)
                .aspectRatio(vm.aspect, contentMode: .fit)
                .frame(maxHeight: 520)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack {
                Button { vm.togglePlay() } label: {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
                }
                Text("\(RecordingRow.format(duration: vm.currentTime)) / \(RecordingRow.format(duration: vm.duration))")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Text(String(localized: "Durata finale") + ": " + RecordingRow.format(duration: vm.model.keptDuration))
                    .font(.subheadline.monospacedDigit())
            }
            TimelineView(vm: vm)
            HStack(spacing: 10) {
                Button { vm.markSelectionStart() } label: { Label(String(localized: "Inizio qui"), systemImage: "arrow.right.to.line") }
                    .buttonStyle(.bordered)
                Button { vm.markSelectionEnd() } label: { Label(String(localized: "Fine qui"), systemImage: "arrow.left.to.line") }
                    .buttonStyle(.bordered)
                Spacer()
                Text(String(localized: "Selezione") + ": " + RecordingRow.format(duration: vm.selection.duration))
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Button { vm.removeSelection() } label: { Label(String(localized: "Rimuovi"), systemImage: "scissors") }
                    .buttonStyle(.borderedProminent).tint(.red)
                Button { vm.undo() } label: { Label(String(localized: "Annulla"), systemImage: "arrow.uturn.backward") }
                    .buttonStyle(.bordered).disabled(!vm.canUndo)
                Spacer()
                Button { vm.player.pause(); vm.isPlaying = false; showExport = true } label: { Label(String(localized: "Esporta"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.model.kept.isEmpty)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .navigationTitle(file.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showExport) { ExportSheet(file: file, kept: vm.model.kept, store: store) }
        .task { await vm.load() }
        .onDisappear { vm.player.pause() }
    }
}
