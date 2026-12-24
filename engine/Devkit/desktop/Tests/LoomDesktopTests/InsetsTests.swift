@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class InsetsTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let page = """
    meta scrollState = "y"
    state y = 0
    state doubled = 0
    ZStack {
        Rect().onChange(of: y) { doubled = y * 2 }
        ScrollView { VStack(spacing: 0) { for i in range(20) key i { Rect().frame(width: 200, height: 20) } } }.frame(width: 200, height: 100).id("list")
    }
    """

    func testAPageKnowsWhereItsListIsInTheSameFrame() throws {
        let screen = try Screen(document: LoomCompiler.compile(page), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        XCTAssertEqual(screen.runtime.value(of: "y")?.asDouble, 0)
        for (step, expected) in [(-30.0, 30.0), (-500, 300), (40, 260)].enumerated() {
            screen.scroll(CGPoint(x: 100, y: 50), dx: 0, dy: expected.0, precise: true)
            screen.frame(size, scale: 1, time: Double(step + 1))
            XCTAssertEqual(screen.runtime.value(of: "y")?.asDouble, expected.1)
            XCTAssertEqual(screen.runtime.value(of: "doubled")?.asDouble, expected.1 * 2)
        }
    }

    func testInsetsMoveTheContentAndTheReportedPosition() throws {
        let screen = try Screen(document: LoomCompiler.compile(page), title: "", size: size, state: [:])
        screen.insets = (top: 30, bottom: 10)
        screen.frame(size, scale: 1, time: 0)
        let start = try XCTUnwrap(screen.runtime.value(of: "y")?.asDouble)
        screen.scroll(CGPoint(x: 100, y: 50), dx: 0, dy: -5000, precise: true)
        screen.frame(size, scale: 1, time: 1)
        XCTAssertEqual(try XCTUnwrap(screen.runtime.value(of: "y")?.asDouble) - start, 340)
    }
}
