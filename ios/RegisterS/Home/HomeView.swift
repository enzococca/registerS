import SwiftUI

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header.padding(.top, 8).padding(.bottom, 12)
                list
            }
            .navigationTitle("RegisterS")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: RecordingFile.self) { EditorView(file: $0, store: vm.store) }
            .background(PickerHost(picker: $vm.picker).frame(width: 1, height: 1).opacity(0.02), alignment: .topLeading)
            .sheet(item: $vm.compressFile) { f in ExportSheet(file: f, kept: nil, store: vm.store) }
            .alert(String(localized: "Microfono non autorizzato"), isPresented: $vm.micDenied) { settingsButtons }
            .alert(String(localized: "Camera non autorizzata"), isPresented: $vm.cameraDenied) { settingsButtons }
            .alert(String(localized: "Spazio insufficiente"), isPresented: $vm.freeSpaceAlert) { Button("OK", role: .cancel) {} } message: { Text(String(localized: "Libera almeno 500 MB.")) }
            .alert(String(localized: "Errore"), isPresented: Binding(get: { vm.broadcast.lastError != nil }, set: { if !$0 { vm.broadcast.lastError = nil } })) { Button("OK", role: .cancel) {} } message: { Text(vm.broadcast.lastError ?? "") }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in vm.store.reload() }
            .onAppear {
                #if DEBUG
                if CommandLine.arguments.contains("-openFirstRecording"), let f = vm.store.recordings.first { path.append(f) }
                #endif
            }
        }
    }

    private var settingsButtons: some View {
        Group {
            Button(String(localized: "Apri Impostazioni")) { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
            Button("OK", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(spacing: 18) {
            HStack(alignment: .center, spacing: 24) {
                RecordButton(isRecording: vm.isRecording) { vm.toggleRecord() }
                if vm.camera.enabled {
                    CameraPreview(controller: vm.camera)
                        .frame(width: vm.camera.inlineSize.width, height: vm.camera.inlineSize.height)
                        .overlay { if vm.camera.isPiPActive { Image(systemName: "pip.exit").font(.title2).foregroundStyle(.white.opacity(0.7)) } }
                }
            }
            Text(vm.isRecording ? String(localized: "Registrazione in corso…") : String(localized: "Tocca per registrare lo schermo"))
                .font(.subheadline).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { chips }
                VStack(spacing: 10) { chips }
            }
            .disabled(vm.isRecording)
            if vm.camera.enabled {
                VStack(spacing: 6) {
                    Text(String(localized: "Dimensione riquadro camera")).font(.caption).foregroundStyle(.secondary)
                    Picker("", selection: Binding(get: { vm.camera.size }, set: { vm.camera.size = $0 })) {
                        ForEach(CameraWindowSize.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                }
            }
            if vm.camera.enabled && !vm.camera.keepsRunningInBackground {
                Text(String(localized: "Su questo dispositivo la camera compare nel video solo mentre RegisterS è aperta."))
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
            }
        }
        .padding(.horizontal)
    }

    @ViewBuilder private var chips: some View {
        ToggleChip(title: String(localized: "Microfono"), systemImage: "mic.fill",
                   isOn: Binding(get: { vm.broadcast.micEnabled }, set: { vm.setMic($0) }))
        ToggleChip(title: String(localized: "Camera frontale"), systemImage: "person.crop.circle",
                   isOn: Binding(get: { vm.camera.enabled }, set: { vm.setCamera($0) }))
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
                    .onDelete { idx in idx.map { vm.store.recordings[$0] }.forEach { vm.store.delete($0) } }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}
