import SwiftUI
import ReplayKit

/// Hosts the (hidden) system broadcast picker so the app can trigger it from its own button.
struct PickerHost: UIViewRepresentable {
    @Binding var picker: RPSystemBroadcastPickerView?

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = BroadcastController.makePickerView()
        DispatchQueue.main.async { picker = v }
        return v
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
