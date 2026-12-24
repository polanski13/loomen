@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ReloadTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)

    private func open(_ source: String, over old: Screen? = nil) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        if let old { screen.take(over: old) }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func list(_ rows: Int, _ height: Int = 50) -> String {
        """
        ScrollView { VStack(spacing: 0) { for row in range(\(rows)) key row { Rect().frame(width: 200, height: \(height)) } } }.frame(width: 200, height: 200)
        """
    }

    func testAChangedScreenKeepsTheValuesOfTheOldOne() throws {
        let old = try open("state open = false\nstate name = \"a\"\nText(open ? name : \"closed\")")
        old.give("open", .bool(true))
        old.give("name", .string("b"))
        let made = try open("state open = false\nstate name = \"a\"\nstate more = 3\nText(open ? name : \"closed\").padding(4)", over: old)
        XCTAssertEqual(made.runtime.value(of: "open"), .bool(true))
        XCTAssertEqual(made.runtime.value(of: "name"), .string("b"))
        XCTAssertEqual(made.runtime.value(of: "more")?.asInt, 3)
    }

    func testANewStartingValueWinsOverTheOldOne() throws {
        let old = try open("state level = 0.2\nText(level)")
        old.give("level", .double(0.9))
        XCTAssertEqual(try open("state level = 0.5\nText(level)", over: old).runtime.value(of: "level")?.asDouble, 0.5)
        XCTAssertEqual(try open("state level = \"low\"\nText(level)", over: old).runtime.value(of: "level")?.asString, "low")
    }

    func testAPasswordIsNotCarriedOver() throws {
        let source = "state word = \"\"\nTextField(\"Password\", text: $word).secure()", old = try open(source)
        old.give("word", .string("open sesame"))
        XCTAssertEqual(old.runtime.value(of: "word")?.asString, "open sesame")
        XCTAssertEqual(try open(source, over: old).runtime.value(of: "word")?.asString, "")
    }

    func testAListStaysWhereItWasScrolled() throws {
        let old = try open(list(40))
        old.slide.ask("", .first(630), over: 0)
        old.frame(size, scale: 1, time: 0.1)
        XCTAssertEqual(old.offset(of: ""), 630)
        XCTAssertEqual(try open(list(40, 60), over: old).offset(of: ""), 630)
        XCTAssertEqual(try open(list(5), over: old).offset(of: ""), 50)
        XCTAssertNil(try open("Text(\"a\")", over: old).offset(of: ""))
    }

    func testASecondListIsFoundByItsName() throws {
        let one = "ScrollView { VStack(spacing: 0) { for n in range(30) key n { Rect().frame(width: 100, height: 40) } } }.frame(width: 100, height: 200)"
        let source = "HStack(spacing: 0) { \(one)\n\(one).id(\"right\") }", old = try open(source)
        old.slide.ask("right", .offset(320), over: 0)
        old.frame(size, scale: 1, time: 0.1)
        XCTAssertEqual(old.offset(of: "right"), 320)
        let made = try open(source + ".padding(0)", over: old)
        XCTAssertEqual(made.offset(of: "right"), 320)
        XCTAssertEqual(made.offset(of: ""), 0)
    }
}
