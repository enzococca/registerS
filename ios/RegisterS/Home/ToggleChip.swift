import SwiftUI

struct ToggleChip: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(isOn ? Color.red : Color.secondary)
            Text(title).font(.subheadline).lineLimit(1).fixedSize()
            Toggle("", isOn: $isOn).labelsHidden().tint(.red)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.secondary.opacity(0.12)).clipShape(Capsule())
    }
}
