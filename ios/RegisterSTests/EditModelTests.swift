import XCTest
@testable import RegisterS

final class EditModelTests: XCTestCase {
    func testMarkTimeFollowsTheCuts() {
        let kept = [TimeRange(start: 0, end: 2), TimeRange(start: 5, end: 9)]
        XCTAssertEqual(kept.exportedTime(ofSource: 1)!, 1, accuracy: 1e-9)
        XCTAssertEqual(kept.exportedTime(ofSource: 6.5)!, 3.5, accuracy: 1e-9) // 2 s kept before + 1.5 s into the second piece
        XCTAssertNil(kept.exportedTime(ofSource: 3))  // inside the removed part
        XCTAssertNil(kept.exportedTime(ofSource: 9))  // past the end
    }
    func testMarkAppearancePopsThenFades() {
        XCTAssertNil(TapMark.appearance(age: -0.01))
        XCTAssertNil(TapMark.appearance(age: TapMark.duration))
        XCTAssertEqual(TapMark.appearance(age: 0)!.scale, 1.6, accuracy: 1e-9)
        XCTAssertEqual(TapMark.appearance(age: 0.4)!.scale, 1, accuracy: 1e-9)
        XCTAssertEqual(TapMark.appearance(age: 0.4)!.alpha, 1, accuracy: 1e-9)
        XCTAssertLessThan(TapMark.appearance(age: TapMark.duration - 0.05)!.alpha, 0.2)
    }
    func testNoRemovalsKeepsWhole() {
        let m = EditModel(duration: 10)
        XCTAssertEqual(m.kept, [TimeRange(start: 0, end: 10)])
        XCTAssertEqual(m.keptDuration, 10, accuracy: 1e-9)
    }
    func testSingleRemovalSplits() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: 2, end: 4))
        XCTAssertEqual(m.kept, [TimeRange(start: 0, end: 2), TimeRange(start: 4, end: 10)])
    }
    func testOverlappingAndAdjacentMerge() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: 5, end: 7))
        m.remove(TimeRange(start: 1, end: 3))
        m.remove(TimeRange(start: 2, end: 5))
        XCTAssertEqual(m.mergedRemoved, [TimeRange(start: 1, end: 7)])
        XCTAssertEqual(m.kept, [TimeRange(start: 0, end: 1), TimeRange(start: 7, end: 10)])
    }
    func testClampAndIgnoreEmptyOrInverted() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: -5, end: 1))
        m.remove(TimeRange(start: 9, end: 20))
        m.remove(TimeRange(start: 5, end: 5))
        m.remove(TimeRange(start: 6, end: 4))
        XCTAssertEqual(m.mergedRemoved, [TimeRange(start: 0, end: 1), TimeRange(start: 9, end: 10)])
    }
    func testTinySegmentsDropped() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: 0, end: 4))
        m.remove(TimeRange(start: 4.05, end: 10))
        XCTAssertEqual(m.kept, [])
        XCTAssertEqual(m.keptDuration, 0, accuracy: 1e-9)
    }
    func testUndoRemovesLast() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: 1, end: 2))
        m.remove(TimeRange(start: 5, end: 6))
        m.undo()
        XCTAssertEqual(m.mergedRemoved, [TimeRange(start: 1, end: 2)])
        m.undo(); m.undo()
        XCTAssertEqual(m.mergedRemoved, [])
    }
    func testIsRemovedAndNextKeptStart() {
        var m = EditModel(duration: 10)
        m.remove(TimeRange(start: 2, end: 4))
        XCTAssertTrue(m.isRemoved(3))
        XCTAssertFalse(m.isRemoved(1))
        XCTAssertEqual(m.nextKeptStart(after: 3), 4)
        m.remove(TimeRange(start: 8, end: 10))
        XCTAssertNil(m.nextKeptStart(after: 9))
    }
}
