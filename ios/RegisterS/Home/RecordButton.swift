import SwiftUI

struct RecordButton: View {
    let isRecording: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.2), lineWidth: 6).frame(width: 140, height: 140)
                if isRecording {
                    RoundedRectangle(cornerRadius: 14).fill(Color.red).frame(width: 66, height: 66)
                } else {
                    Circle().fill(Color.red).frame(width: 118, height: 118)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: isRecording)
        .sensoryFeedback(.impact, trigger: isRecording)
        .accessibilityLabel(isRecording ? String(localized: "Ferma") : String(localized: "Registra"))
    }
}
