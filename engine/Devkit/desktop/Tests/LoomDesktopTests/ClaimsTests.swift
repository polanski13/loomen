@testable import LoomDesktop
import LoomCompiler
import XCTest

final class ClaimsTests: XCTestCase {
    private func screen(_ source: String, paper: String? = "none") throws -> Screen {
        let size = CGSize(width: 100, height: 40)
        let made = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:], paper: paper)
        made.frame(size, scale: 1, time: 0)
        return made
    }

    func testAButtonOnAScreenThatLetsClicksThroughIsStillClaimed() throws {
        let bar = try screen("""
        ZStack(alignment: .topLeading) {
            Rect().fill("#ff0000").frame(width: 30, height: 40).margin(leading: 60)
            Rect().frame(width: 40, height: 40).onTap { emit("back") }
        }.frame(width: 100, height: 40).hitThrough()
        """)
        XCTAssertTrue(bar.claims(CGPoint(x: 20, y: 20)))
        XCTAssertFalse(bar.claims(CGPoint(x: 50, y: 20)), "nothing is drawn here")
        XCTAssertFalse(bar.claims(CGPoint(x: 70, y: 20)), "a picture on a screen that lets clicks through")
    }

    func testAPartThatLetsClicksThroughClaimsNothing() throws {
        let page = try screen("""
        ZStack(alignment: .topLeading) {
            ZStack { Rect().frame(width: 40, height: 40).onTap { emit("under") } }.frame(width: 40, height: 40).hitThrough()
            Rect().fill("#ff0000").frame(width: 30, height: 40).margin(leading: 60)
        }.frame(width: 100, height: 40)
        """)
        XCTAssertFalse(page.claims(CGPoint(x: 20, y: 20)))
        XCTAssertTrue(page.claims(CGPoint(x: 70, y: 20)))
    }

    func testAScreenWithItsOwnBackgroundClaimsEveryPoint() throws {
        let page = try screen("Rect().frame(width: 10, height: 10).hitThrough()", paper: "background")
        XCTAssertTrue(page.claims(CGPoint(x: 90, y: 35)))
    }
}
