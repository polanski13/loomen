@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class SpotTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private let list = """
    import scroll
    on go(y) { scroll.toOffset("list", y, false) }
    ScrollView { VStack(spacing: 0) { for i in range(40) key i { Rect().frame(width: 60, height: 20).margin(leading: 5).id("row-\\(i)") } } }.frame(width: 200, height: 100).id("list")
    """

    func testAScrolledRowIsWhereItShows() throws {
        let screen = try open(list), spot = Spot(main: screen, inner: [:]), before = try XCTUnwrap(spot.area("row-10"))
        XCTAssertEqual(before.minY, 200)
        XCTAssertEqual(before.size, CGSize(width: 60, height: 20))
        XCTAssertTrue(screen.call("go", [150]))
        screen.frame(size, scale: 1, time: 1)
        XCTAssertEqual(spot.area("row-10"), before.offsetBy(dx: 0, dy: -150))
        XCTAssertNil(spot.area("row-40"))
        XCTAssertNil(spot.area("nobody/row-10"))
    }

    func testANestedPaneAddsItsOwnPlace() throws {
        let deep = try open("Rect().frame(width: 10, height: 12).margin(leading: 3, top: 4).id(\"dot\")")
        let middle = try open("ZStack(alignment: .topLeading) { Media(\"deep\").frame(width: 50, height: 50).margin(leading: 20, top: 30) }.frame(width: 200, height: 100)")
        let main = try open("ZStack(alignment: .topLeading) { Media(\"middle\").frame(width: 100, height: 90).margin(leading: 7, top: 9) }.frame(width: 200, height: 100)")
        let own = try XCTUnwrap(Spot(main: deep, inner: [:]).area("dot"))
        XCTAssertEqual(Spot(main: main, inner: ["middle": middle, "deep": deep]).area("deep/dot"), own.offsetBy(dx: 27, dy: 39))
        XCTAssertNil(Spot(main: main, inner: ["deep": deep]).area("deep/dot"), "a pane that is not on the screen has no place")
    }
}
