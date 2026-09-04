import XCTest
import ImageIO
@testable import RegisterS

final class OrientationMathTests: XCTestCase {
    let portrait = CGSize(width: 1179, height: 2556)
    func testUprightSwapsForLandscape() {
        XCTAssertEqual(OrientationMath.uprightSize(buffer: portrait, orientation: .right), CGSize(width: 2556, height: 1179))
        XCTAssertEqual(OrientationMath.uprightSize(buffer: portrait, orientation: .left), CGSize(width: 2556, height: 1179))
        XCTAssertEqual(OrientationMath.uprightSize(buffer: portrait, orientation: .up), portrait)
        XCTAssertEqual(OrientationMath.uprightSize(buffer: portrait, orientation: .down), portrait)
    }
    func testCanvasCapsLongEdgeEven() {
        let c = OrientationMath.canvasSize(upright: CGSize(width: 2556, height: 1179), maxLongEdge: 1920)
        XCTAssertEqual(c, CGSize(width: 1920, height: 886))
        XCTAssertEqual(OrientationMath.canvasSize(upright: CGSize(width: 1179, height: 2556), maxLongEdge: 1920), CGSize(width: 886, height: 1920))
        XCTAssertEqual(OrientationMath.canvasSize(upright: CGSize(width: 750, height: 1334), maxLongEdge: 1920), CGSize(width: 750, height: 1334))
    }
    func testFitTransformLetterboxesLandscapeIntoPortrait() {
        let t = OrientationMath.fitTransform(source: CGSize(width: 1920, height: 886), canvas: CGSize(width: 886, height: 1920))
        let scaled = CGRect(origin: .zero, size: CGSize(width: 1920, height: 886)).applying(t)
        XCTAssertEqual(scaled.width, 886, accuracy: 0.01)
        XCTAssertEqual(scaled.midX, 443, accuracy: 0.01)
        XCTAssertEqual(scaled.midY, 960, accuracy: 0.01)
    }
    func testNeedsRender() {
        let c = CGSize(width: 886, height: 1920)
        XCTAssertFalse(OrientationMath.needsRender(buffer: c, orientation: .up, canvas: c))
        XCTAssertTrue(OrientationMath.needsRender(buffer: c, orientation: .right, canvas: c))
        XCTAssertTrue(OrientationMath.needsRender(buffer: portrait, orientation: .up, canvas: c))
    }
}
