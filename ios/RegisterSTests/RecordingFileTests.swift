import XCTest
@testable import RegisterS

final class RecordingFileTests: XCTestCase {
    func testBaseNameFormat() {
        var c = DateComponents(); c.year = 2026; c.month = 9; c.day = 4; c.hour = 7; c.minute = 30; c.second = 12
        let d = Calendar.current.date(from: c)!
        XCTAssertEqual(RecordingFile.newBaseName(date: d), "20260904-073012")
    }
    func testDerivedURLs() {
        let f = RecordingFile(url: URL(fileURLWithPath: "/tmp/20260904-073012.mp4"))
        XCTAssertEqual(f.micURL.lastPathComponent, "20260904-073012-mic.m4a")
        XCTAssertEqual(f.sidecarURL.lastPathComponent, "20260904-073012.json")
        XCTAssertFalse(f.isExport)
        XCTAssertTrue(RecordingFile(url: URL(fileURLWithPath: "/tmp/20260904-073012-export-081500.mp4")).isExport)
    }
    func testSidecarOffset() {
        let s = RecordingSidecar(micStart: 100.0, screenStart: 103.25)
        XCTAssertEqual(s.micOffset!, 3.25, accuracy: 1e-9)
        XCTAssertNil(RecordingSidecar(micStart: nil, screenStart: 1).micOffset)
    }
}
