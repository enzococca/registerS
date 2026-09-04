import XCTest
@testable import RegisterS

final class ExportPresetTests: XCTestCase {
    func testOriginalKeepsSize() {
        XCTAssertEqual(ExportPreset.original.outputSize(for: CGSize(width: 1179, height: 2556)), CGSize(width: 1178, height: 2556))
    }
    func testMediumScalesLongEdgePortrait() {
        let s = ExportPreset.medium.outputSize(for: CGSize(width: 1179, height: 2556))
        XCTAssertEqual(s.height, 1280); XCTAssertEqual(s.width, 590)
    }
    func testSmallScalesLongEdgeLandscape() {
        let s = ExportPreset.small.outputSize(for: CGSize(width: 2556, height: 1179))
        XCTAssertEqual(s.width, 854); XCTAssertEqual(s.height, 394)
    }
    func testNeverUpscales() {
        XCTAssertEqual(ExportPreset.medium.outputSize(for: CGSize(width: 640, height: 480)), CGSize(width: 640, height: 480))
    }
    func testBitrates() {
        XCTAssertEqual(ExportPreset.medium.bitrate(for: .zero, sourceBitrate: nil), 4_000_000)
        XCTAssertEqual(ExportPreset.small.bitrate(for: .zero, sourceBitrate: nil), 1_500_000)
        XCTAssertEqual(ExportPreset.original.bitrate(for: .zero, sourceBitrate: 12_000_000), 12_000_000)
        XCTAssertEqual(ExportPreset.original.bitrate(for: .zero, sourceBitrate: 2_000_000), 8_000_000)
    }
}
