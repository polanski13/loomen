@testable import LoomDesktop
import LoomCompiler
import XCTest

final class NestedScrollTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let page = """
    ScrollView { VStack(spacing: 0) {
        Rect().frame(width: 200, height: 40)
        Media("part").frame(width: 200, height: 260)
    } }.frame(width: 200, height: 100).id("page")
    """

    private func list(_ height: Int) -> String {
        "ScrollView { VStack(spacing: 0) { for i in range(\(height / 20)) key i { Rect().frame(width: 200, height: 20) } } }.frame(width: 200, height: 260).id(\"list\")"
    }

    private func open(_ height: Int) throws -> (Screen, Screen) {
        let outer = try Screen(document: LoomCompiler.compile(page), title: "", size: size, state: [:])
        let inner = try Screen(document: LoomCompiler.compile(list(height)), title: "", size: CGSize(width: 200, height: 260), state: [:])
        outer.embedded = { $0 == "part" ? inner : nil }
        for time in [0, 0.1] { outer.frame(size, scale: 1, time: time) }
        return (outer, inner)
    }

    private func roll(_ screen: Screen, _ dy: Double) {
        screen.scroll(CGPoint(x: 100, y: 70), dx: 0, dy: dy, precise: true)
        screen.frame(size, scale: 1, time: 1)
    }

    func testAListWithNothingToScrollLeavesTheWheelToThePage() throws {
        let (outer, inner) = try open(100)
        roll(outer, -30)
        XCTAssertEqual(outer.offset(of: "page"), 30)
        XCTAssertEqual(inner.offset(of: "list"), 0)
    }

    func testAListLongerThanItsPlaceTakesTheWheel() throws {
        let (outer, inner) = try open(900)
        roll(outer, -30)
        XCTAssertTrue(inner.claims(CGPoint(x: 100, y: 30)))
        XCTAssertEqual(outer.offset(of: "page"), 0)
        XCTAssertEqual(inner.offset(of: "list"), 30)
    }
}
