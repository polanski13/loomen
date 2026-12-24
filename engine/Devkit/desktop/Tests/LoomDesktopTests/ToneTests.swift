@testable import LoomDesktop
import XCTest

final class ToneTests: XCTestCase {
    func testARenamedPersonKeepsTheColour() {
        for name in ["Mira Lindqvist", "Ada Park", "Loom Builders", "Oskar Berg", "Studio Desk"] {
            XCTAssertEqual(Painter.tone("avatar:Somebody Else:like:" + name), Painter.tone("avatar:" + name))
            XCTAssertEqual(Painter.tone("peer:Somebody Else:like:" + name), Painter.tone("avatar:" + name))
        }
    }

    func testLettersSizeDoesNotChangeTheColour() {
        XCTAssertEqual(Painter.tone("peer:Ada Park:letters:13"), Painter.tone("avatar:Ada Park"))
        XCTAssertEqual(Painter.tone("peer:Ada Vega:like:Ada Park:letters:13"), Painter.tone("avatar:Ada Park"))
    }

    func testPartsAreReadByName() {
        let parts = "peer:Ada Vega:like:Ada Park:letters:13".split(separator: ":")
        XCTAssertEqual(Painter.after("letters", parts), "13")
        XCTAssertEqual(Painter.after("like", parts), "Ada Park")
        XCTAssertNil(Painter.after("like", "avatar:like:like".split(separator: ":")))
        XCTAssertNil(Painter.after("letters", "peer:letters".split(separator: ":")))
    }

    func testOddNamesStayInsideTheList() {
        for name in ["", ":", "avatar:", "avatar::like:", "avatar:a:like:", "peer:::::", "photo", "avatar:\u{1F98A}:like:\u{1F98A}"] {
            XCTAssertTrue((0..<16).contains(Painter.tone(name)), name)
        }
    }
}
