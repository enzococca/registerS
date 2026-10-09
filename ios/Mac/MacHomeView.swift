import SwiftUI

struct MacHomeView: View {
    @ObservedObject var vm: MacHomeViewModel
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header.padding(.top, 20).padding(.bottom, 16)
                Divider()
                list
            }
            .navigationTitle("RegisterS")
            .navigationDestination(for: RecordingFile.self) { EditorView(file: $0, store: vm.store) }
            .sheet(isPresented: Binding(get: { vm.windowChoices != nil }, set: { if !$0 { vm.windowChoices = nil } })) { windowPicker }
            .sheet(item: $vm.compressFile) { f in ExportSheet(file: f, kept: nil, store: vm.store) }
            .alert(String(localized: "Registrazione schermo non autorizzata"), isPresented: $vm.screenPermissionDenied) {
                Button(String(localized: "Apri Impostazioni di Sistema")) { vm.openScreenRecordingSettings() }
                Button("OK", role: .cancel) {}
            } message: {
                Text(String(localized: "Consenti a RegisterS di registrare lo schermo in Privacy e sicurezza → Registrazione schermo, poi riprova."))
            }
            .alert(String(localized: "Errore"), isPresented: Binding(get: { vm.lastError != nil }, set: { if !$0 { vm.lastError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(vm.lastError ?? "") }
            .onAppear {
                #if DEBUG
                if CommandLine.arguments.contains("-openFirstRecording"), let f = vm.store.recordings.first { path.append(f) }
                #endif
            }
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            RecordButton(isRecording: vm.isRecording) { vm.toggleRecord() }
                .disabled(vm.isBusy)
            Text(vm.isRecording ? String(localized: "Registrazione in corso…") + " " + RecordingRow.format(duration: vm.elapsed)
                                : String(localized: "Tocca per registrare lo schermo"))
                .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            Picker("", selection: $vm.captureMode) {
                ForEach(MacHomeViewModel.CaptureMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320).disabled(vm.isRecording)
            if vm.captureMode == .window && (vm.cameraEnabled || vm.clicksEnabled) {
                Text(String(localized: "In modalità Finestra la camera e il pallino non entrano nel video."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                ToggleChip(title: String(localized: "Microfono"), systemImage: "mic.fill",
                           isOn: Binding(get: { vm.micEnabled }, set: { vm.setMic($0) }))
                ToggleChip(title: String(localized: "Camera frontale"), systemImage: "person.crop.circle",
                           isOn: Binding(get: { vm.cameraEnabled }, set: { vm.setCamera($0) }))
                ToggleChip(title: String(localized: "Evidenzia clic"), systemImage: "cursorarrow.click.2", isOn: $vm.clicksEnabled)
            }
            .disabled(vm.isRecording)
        }
        .padding(.horizontal)
    }

    private var windowPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(String(localized: "Scegli la finestra da registrare")).font(.headline)
                Spacer()
                Button(String(localized: "Annulla")) { vm.windowChoices = nil }
            }
            if (vm.windowChoices ?? []).isEmpty {
                Text(String(localized: "Nessuna finestra aperta da registrare.")).foregroundStyle(.secondary)
            }
            List(vm.windowChoices ?? []) { choice in
                Button { vm.record(choice) } label: {
                    HStack(spacing: 10) {
                        if let icon = choice.icon { Image(nsImage: icon).resizable().frame(width: 28, height: 28) }
                        VStack(alignment: .leading) {
                            Text(choice.title).lineLimit(1)
                            Text(choice.appName).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .frame(width: 440, height: 420)
    }

    private var list: some View {
        Group {
            if vm.store.recordings.isEmpty {
                ContentUnavailableView(String(localized: "Nessuna registrazione"), systemImage: "record.circle",
                                       description: Text(String(localized: "Tocca il tasto rosso per iniziare.")))
            } else {
                List {
                    ForEach(vm.store.recordings) { f in
                        NavigationLink(value: f) { RecordingRow(file: f, store: vm.store) }
                            .contextMenu {
                                Button { vm.compressFile = f } label: { Label(String(localized: "Comprimi"), systemImage: "arrow.down.circle") }
                                Button(role: .destructive) { vm.store.delete(f) } label: { Label(String(localized: "Elimina"), systemImage: "trash") }
                            }
                    }
                }
            }
        }
    }
}
