import SwiftUI
import AVFoundation

/// Inline camera preview on the Home screen; also the PiP source view.
struct CameraPreview: UIViewRepresentable {
    let controller: CameraPiPController

    func makeUIView(context: Context) -> PreviewHostView {
        let v = PreviewHostView()
        v.previewLayer = controller.makePreviewLayer()
        v.layer.addSublayer(v.previewLayer!)
        v.layer.cornerRadius = 14
        v.layer.masksToBounds = true
        v.backgroundColor = .black
        controller.attachPiP(sourceView: v)
        return v
    }
    func updateUIView(_ uiView: PreviewHostView, context: Context) {}
    static func dismantleUIView(_ uiView: PreviewHostView, coordinator: ()) {}

    final class PreviewHostView: UIView {
        var previewLayer: AVCaptureVideoPreviewLayer?
        override func layoutSubviews() { super.layoutSubviews(); previewLayer?.frame = bounds }
    }
}
