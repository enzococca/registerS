import SwiftUI
#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
extension PlatformImage { convenience init(cg: CGImage) { self.init(cgImage: cg) } }
extension Image { init(platformImage: PlatformImage) { self.init(uiImage: platformImage) } }
#else
import AppKit
typealias PlatformImage = NSImage
extension PlatformImage { convenience init(cg: CGImage) { self.init(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)) } }
extension Image { init(platformImage: PlatformImage) { self.init(nsImage: platformImage) } }
#endif

extension View {
    /// Inline navigation title on iOS, no-op on macOS.
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
    /// Medium/large sheet detents on iOS, fixed size on macOS.
    @ViewBuilder func sheetSizing() -> some View {
        #if os(iOS)
        self.presentationDetents([.medium, .large])
        #else
        self.frame(minWidth: 440, minHeight: 480)
        #endif
    }
}
