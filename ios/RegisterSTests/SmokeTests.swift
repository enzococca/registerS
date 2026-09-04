import XCTest
@testable import RegisterS

final class SmokeTests: XCTestCase {
    func testAppGroupId() { XCTAssertEqual(AppGroup.id, "group.com.enzo.registers") }
}
