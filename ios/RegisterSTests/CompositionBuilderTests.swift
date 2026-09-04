import XCTest
@testable import RegisterS

final class CompositionBuilderTests: XCTestCase {
    func testOffsetApplied() {
        let r = CompositionBuilder.micRange(for: TimeRange(start: 0, end: 10), offset: 3, micDuration: 60)!
        XCTAssertEqual(r.start, 3, accuracy: 1e-9); XCTAssertEqual(r.end, 13, accuracy: 1e-9)
    }
    func testClampedToMicDuration() {
        let r = CompositionBuilder.micRange(for: TimeRange(start: 50, end: 70), offset: 3, micDuration: 60)!
        XCTAssertEqual(r.end, 60, accuracy: 1e-9)
    }
    func testNilWhenOutside() {
        XCTAssertNil(CompositionBuilder.micRange(for: TimeRange(start: 58, end: 70), offset: 3, micDuration: 60))
    }
    func testNegativeOffsetClampsStart() {
        let r = CompositionBuilder.micRange(for: TimeRange(start: 0, end: 10), offset: -2, micDuration: 60)!
        XCTAssertEqual(r.start, 0, accuracy: 1e-9); XCTAssertEqual(r.end, 8, accuracy: 1e-9)
    }
}
