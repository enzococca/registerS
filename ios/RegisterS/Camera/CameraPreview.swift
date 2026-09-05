import SwiftUI
import AVFoundation

/// Inline camera preview on the Home screen; also the view the PiP window animates from.
struct CameraPreview: UIViewRepresentable {
    let controller: CameraPiPController

    func makeUIView(context: Context) -> HostView {
        let v = HostView()
        v.controller = controller
        v.layer.cornerRadius = 14
        v.layer.masksToBounds = true
        v.backgroundColor = .black
        controller.attachInline(host: v)
        return v
    }
    func updateUIView(_ uiView: HostView, context: Context) {}

    /// PiP needs a source view that is already in a window, so attach again once it is.
    final class HostView: UIView {
        weak var controller: CameraPiPController?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { controller?.attachInline(host: self) }
        }
    }
}
