import SwiftUI

struct ExportSheet: View {
    let file: RecordingFile
    /// nil = whole recording (plain compression).
    let kept: [TimeRange]?
    @ObservedObject var store: RecordingStore
    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable { case choosing, exporting(Double), done(URL), failed(String) }
    @State private var phase: Phase = .choosing
    @State private var preset: ExportPreset = .medium
    @State private var info: RecordingInfo?
    @State private var exporter: Exporter?
    @State private var saved = false
    @State private var saveError: String?

    private var segments: [TimeRange] { kept ?? [TimeRange(start: 0, end: info?.duration ?? 0)] }
    private var keptDuration: Double { segments.reduce(0) { $0 + $1.duration } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                switch phase {
                case .choosing: chooser
                case .exporting(let p):
                    VStack(spacing: 12) {
                        ProgressView(value: p).progressViewStyle(.linear)
                        Text(String(localized: "Esportazione in corso…")).foregroundStyle(.secondary)
                        Text("\(Int(p * 100)) %").font(.title3.monospacedDigit())
                    }.padding(.top, 40)
                    Button(String(localized: "Annulla"), role: .cancel) { exporter?.cancel() }
                case .done(let url): doneView(url)
                case .failed(let msg):
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
                        Text(String(localized: "Errore di esportazione")).font(.headline)
                        Text(msg).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(String(localized: "Riprova")) { phase = .choosing }.buttonStyle(.borderedProminent)
                    }.padding(.top, 40)
                }
                Spacer()
            }
            .padding()
            .navigationTitle(kept == nil ? String(localized: "Comprimi") : String(localized: "Esporta"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Chiudi")) { exporter?.cancel(); dismiss() } } }
            .task { info = await store.info(for: file) }
            .interactiveDismissDisabled({ if case .exporting = phase { return true } else { return false } }())
        }
        .presentationDetents([.medium, .large])
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Qualità")).font(.headline)
            ForEach(ExportPreset.allCases) { p in
                Button { preset = p } label: {
                    HStack {
                        Image(systemName: preset == p ? "largecircle.fill.circle" : "circle").foregroundStyle(.red)
                        VStack(alignment: .leading) {
                            Text(p.title).foregroundStyle(.primary)
                            Text(p.subtitle).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(estimate(for: p)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(12).background(Color.secondary.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            Text(String(localized: "Durata finale") + ": " + RecordingRow.format(duration: keptDuration))
                .font(.footnote).foregroundStyle(.secondary)
            Button { start() } label: { Text(String(localized: "Esporta")).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
                .disabled(keptDuration <= 0)
        }
    }

    private func doneView(_ url: URL) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(.green)
            Text(String(localized: "Video pronto")).font(.headline)
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                Text(RecordingRow.format(bytes: Int64(size))).foregroundStyle(.secondary)
            }
            Button {
                Task {
                    do { try await PhotoSaver.save(url); saved = true } catch { saveError = error.localizedDescription }
                }
            } label: {
                Label(saved ? String(localized: "Salvato in Foto") : String(localized: "Salva in Foto"),
                      systemImage: saved ? "checkmark" : "photo.on.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.red).controlSize(.large).disabled(saved)
            ShareLink(item: url) { Label(String(localized: "Condividi"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).controlSize(.large)
            if let saveError { Text(saveError).font(.footnote).foregroundStyle(.red) }
        }
        .padding(.top, 30)
    }

    private func estimate(for p: ExportPreset) -> String {
        guard let info else { return "" }
        let size = CGSize(width: 1179, height: 2556)
        let srcBitrate = info.duration > 0 ? Int(Double(info.fileSize) * 8 / info.duration) : 0
        let v = p.bitrate(for: size, sourceBitrate: srcBitrate)
        let bytes = Int64((Double(v + 128_000) / 8) * keptDuration)
        return "≈ " + RecordingRow.format(bytes: bytes)
    }

    private func start() {
        let ex = Exporter(file: file, kept: segments, preset: preset)
        exporter = ex
        phase = .exporting(0)
        Task {
            let progressTask = Task { for await p in ex.progress { await MainActor.run { if case .exporting = phase { phase = .exporting(p) } } } }
            do {
                let url = try await ex.run()
                progressTask.cancel()
                phase = .done(url)
                store.reload()
            } catch is CancellationError {
                progressTask.cancel(); phase = .choosing
            } catch {
                progressTask.cancel(); phase = .failed(error.localizedDescription)
            }
        }
    }
}
