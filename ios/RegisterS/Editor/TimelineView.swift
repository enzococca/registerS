import SwiftUI

struct TimelineView: View {
    @ObservedObject var vm: EditorViewModel
    @State private var dragMode: DragMode?
    private enum DragMode { case start, end, scrub }
    private let height: CGFloat = 72
    private let handleWidth: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let d = max(vm.duration, 0.001)
            let x: (Double) -> CGFloat = { CGFloat($0 / d) * w }
            let time: (CGFloat) -> Double = { Double(min(max($0, 0), w) / w) * d }
            ZStack(alignment: .leading) {
                thumbnails(width: w)
                Canvas { ctx, size in
                    for r in vm.model.mergedRemoved {
                        // Work on a copy: a clip set on `ctx` itself would stay for the next ranges and hide them.
                        var ctx = ctx
                        let rect = CGRect(x: x(r.start), y: 0, width: x(r.end) - x(r.start), height: size.height)
                        ctx.fill(Path(rect), with: .color(.black.opacity(0.6)))
                        var hatch = Path()
                        var hx = rect.minX - size.height
                        while hx < rect.maxX {
                            hatch.move(to: CGPoint(x: hx, y: size.height)); hatch.addLine(to: CGPoint(x: hx + size.height, y: 0)); hx += 10
                        }
                        ctx.clip(to: Path(rect))
                        ctx.stroke(hatch, with: .color(.white.opacity(0.35)), lineWidth: 1)
                    }
                }
                Canvas { ctx, size in
                    let sx = x(vm.selection.start), ex = x(vm.selection.end)
                    let sel = CGRect(x: sx, y: 0, width: max(ex - sx, 2), height: size.height)
                    ctx.stroke(Path(sel.insetBy(dx: 1.5, dy: 1.5)), with: .color(.red), lineWidth: 3)
                    for hx in [sx, ex] {
                        let r = CGRect(x: hx - handleWidth / 2, y: size.height * 0.15, width: handleWidth, height: size.height * 0.7)
                        ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(.red))
                        ctx.fill(Path(CGRect(x: hx - 1, y: size.height * 0.35, width: 2, height: size.height * 0.3)), with: .color(.white))
                    }
                    for m in vm.marks {
                        ctx.fill(Path(ellipseIn: CGRect(x: x(m.time) - 4, y: 3, width: 8, height: 8)), with: .color(.yellow))
                    }
                    ctx.fill(Path(CGRect(x: x(vm.currentTime) - 1, y: 0, width: 2, height: size.height)), with: .color(.white))
                }
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if dragMode == nil {
                            let sx = x(vm.selection.start), ex = x(vm.selection.end)
                            if abs(v.startLocation.x - sx) <= 22 { dragMode = .start }
                            else if abs(v.startLocation.x - ex) <= 22 { dragMode = .end }
                            else { dragMode = .scrub }
                        }
                        let t = time(v.location.x)
                        switch dragMode {
                        case .start: vm.selection.start = min(max(0, t), vm.selection.end - 0.2); vm.previewCut(at: vm.selection.start)
                        case .end: vm.selection.end = max(min(d, t), vm.selection.start + 0.2); vm.previewCut(at: vm.selection.end)
                        case .scrub: vm.seek(t)
                        case nil: break
                        }
                    }
                    .onEnded { _ in dragMode = nil }
            )
        }
        .frame(height: height)
    }

    private func thumbnails(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if vm.thumbnails.isEmpty {
                Rectangle().fill(Color.secondary.opacity(0.2))
            } else {
                ForEach(Array(vm.thumbnails.enumerated()), id: \.offset) { _, img in
                    Image(platformImage: img).resizable().scaledToFill()
                        .frame(width: width / CGFloat(vm.thumbnails.count), height: height).clipped()
                }
            }
        }
    }
}
