@testable import LoomDesktop
import LoomCompiler
import XCTest

final class QuakeTests: XCTestCase {
    func testSwingsThreePointsToEachSideAndStops() {
        var quake = Quake()
        XCTAssertEqual(quake.offset(at: 5) ?? 9, -3, accuracy: 1e-9)
        XCTAssertEqual(quake.offset(at: 5.02) ?? 9, 0, accuracy: 1e-9)
        XCTAssertEqual(quake.offset(at: 5.04) ?? 9, 3, accuracy: 1e-9)
        XCTAssertEqual(quake.offset(at: 5.08) ?? 9, -3, accuracy: 1e-9)
        XCTAssertNil(quake.offset(at: 5.33))
    }

    func testStaysWithinReachAtAnyMoment() {
        var quake = Quake()
        _ = quake.offset(at: 1)
        for step in 0..<2000 {
            let time = 1 + Double(step) * 0.0003
            guard let offset = quake.offset(at: time) else { return XCTAssertGreaterThan(time, 1.319) }
            XCTAssertLessThanOrEqual(abs(offset), 3 + 1e-9)
        }
        XCTFail("never stopped")
    }

    func testMovesOnlyTheNamedElement() throws {
        let document = try LoomCompiler.compile("""
        VStack(spacing: 0) {
            Rect().frame(width: 40, height: 20).id("field")
            Rect().frame(width: 40, height: 20).id("other")
        }
        """)
        let size = CGSize(width: 100, height: 100), screen = try Screen(document: document, title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        XCTAssertFalse(screen.shake("missing"))
        XCTAssertTrue(screen.shake("field"))
        screen.frame(size, scale: 1, time: 2)
        let field = try XCTUnwrap(screen.runtime.root.first { $0.style.id == "field" }?.renderObject as? Shown)
        let other = try XCTUnwrap(screen.runtime.root.first { $0.style.id == "other" }?.renderObject as? Shown)
        XCTAssertEqual(field.extra.dx, -3, accuracy: 1e-9)
        XCTAssertEqual(other.extra.dx, 0)
        screen.frame(size, scale: 1, time: 2.4)
        XCTAssertEqual(field.extra.dx, 0)
        XCTAssertNil(field.quake)
    }
}
