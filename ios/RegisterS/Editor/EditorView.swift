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
                .overlay { marksOverlay } // right on the fitted video, so 0…1 positions match the picture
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
            if vm.isMarking {
                Text(String(localized: "Tocca il video nel punto da evidenziare con il pallino giallo."))
                    .font(.footnote).foregroundStyle(.secondary)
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
            // Four buttons do not fit a narrow iPhone with full labels: fall back to icons for the two minor ones.
            ViewThatFits(in: .horizontal) { actions(compact: false); actions(compact: true) }
            Spacer(minLength: 0)
        }
        .padding()
        .navigationTitle(file.displayName)
        .inlineTitle()
        .sheet(isPresented: $showExport) { ExportSheet(file: file, kept: vm.model.kept, marks: vm.marks, store: store) }
        .task { await vm.load() }
        .onDisappear { vm.player.pause() }
    }

    private func actions(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            Button { vm.removeSelection() } label: { Label(String(localized: "Rimuovi"), systemImage: "scissors") }
                .buttonStyle(.borderedProminent).tint(.red)
            Group {
                Button { vm.undo() } label: { Label(String(localized: "Annulla"), systemImage: "arrow.uturn.backward") }
                    .buttonStyle(.bordered).disabled(!vm.canUndo)
                if !compact { Spacer() }
                Button { vm.isMarking.toggle() } label: { Label(String(localized: "Pallino"), systemImage: "hand.tap") }
                    .buttonStyle(.bordered).tint(vm.isMarking ? .yellow : nil)
            }
            .labelStyle(CompactableLabelStyle(iconOnly: compact))
            if compact { Spacer() }
            Button { vm.player.pause(); showExport = true } label: { Label(String(localized: "Esporta"), systemImage: "square.and.arrow.up") }
                .buttonStyle(.borderedProminent)
                .disabled(vm.model.kept.isEmpty)
        }
    }

    private struct CompactableLabelStyle: LabelStyle {
        let iconOnly: Bool
        func makeBody(configuration: Configuration) -> some View {
            let label = Label { configuration.title } icon: { configuration.icon }
            if iconOnly { label.labelStyle(.iconOnly) } else { label.labelStyle(.titleAndIcon) }
        }
    }

    /// Dots visible at the current time and, while marking, the layer that turns a tap into a new dot.
    private var marksOverlay: some View {
        GeometryReader { geo in
            let d = TapMarkRenderer.diameter(in: geo.size)
            ZStack {
                if vm.isMarking {
                    Color.clear.contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { v in
                            vm.addMark(x: v.location.x / geo.size.width, y: v.location.y / geo.size.height)
                        })
                }
                ForEach(vm.visibleMarks) { m in
                    if let a = TapMark.appearance(age: vm.currentTime - m.time) {
                        Circle().fill(Color(red: 1, green: 0.84, blue: 0).opacity(0.45))
                            .overlay(Circle().stroke(Color(red: 1, green: 0.84, blue: 0).opacity(0.95), lineWidth: max(2, d * 0.07)))
                            .frame(width: d, height: d).scaleEffect(a.scale).opacity(a.alpha)
                            .position(x: m.x * geo.size.width, y: m.y * geo.size.height)
                    }
                }
            }
        }
        .allowsHitTesting(vm.isMarking)
    }
}
