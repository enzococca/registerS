import SwiftUI

@main
struct RegisterSMacApp: App {
    @StateObject private var vm = MacHomeViewModel()

    var body: some Scene {
        WindowGroup {
            MacHomeView(vm: vm).frame(minWidth: 520, minHeight: 620)
        }
        MenuBarExtra {
            Button(vm.isRecording ? String(localized: "Ferma registrazione") : String(localized: "Registra schermo")) { vm.toggleRecord() }
            Divider()
            Button(String(localized: "Esci")) { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: vm.isRecording ? "record.circle.fill" : "record.circle")
        }
    }
}
