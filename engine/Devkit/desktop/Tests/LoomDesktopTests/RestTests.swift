@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class RestTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)

    private func settled(_ source: String, animated: Double = 0, _ changes: [(String, Value)]) throws -> [Bool] {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        var time = 0.0
        func pass(_ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                screen.frame(size, scale: 1, time: time)
                time += 1.0 / 60
            }
        }
        pass(1)
        let first = screen.awaited != nil
        screen.change(animated) { for (name, value) in changes { $0.set(name, value) } }
        pass(3)
        return [first, screen.awaited != nil]
    }

    private let dots = "ZStack { Circle().frame(width: 8, height: 8).background(\"red\").keyframes(scale: [1, 0.7, 1], duration: 0.6, repeat: true) }.frame(width: 20, height: 20)"

    func testARemovedLoopLetsTheScreenRest() throws {
        XCTAssertEqual(try settled("""
        state typing = true
        VStack { if typing { HStack { \(dots) Text("typing") } } else { Text("done") } }
        """, [("typing", .bool(false))]), [true, false])
    }

    func testARemovedLoopWithATransitionLetsTheScreenRest() throws {
        XCTAssertEqual(try settled("""
        state typing = true
        VStack { if typing { HStack { \(dots) Text("typing") }.transition(.fade) } else { Text("done").transition(.fade) } }.animation(duration: 0.2, curve: "easeOut")
        """, [("typing", .bool(false))]), [true, false])
    }

    func testARowThatStopsTypingLetsTheListRest() throws {
        XCTAssertEqual(try settled("""
        state rows = [["id": "a", "typing": true], ["id": "b", "typing": false]]
        List { for row in rows key row.id { VStack { if row.typing { HStack { \(dots) Text("typing") } } else { Text("done") } }.frame(height: 40).id(row.id).transition("|fade/0.1/easeOut") } }.frame(width: 200, height: 200)
        """, [("rows", .list([.record(LoomRecord(["id": .string("a"), "typing": .bool(false)])), .record(LoomRecord(["id": .string("b"), "typing": .bool(false)]))]))]), [true, false])
    }

    func testAnAnimatedRemovalOfALoopLetsTheScreenRest() throws {
        for inside in [dots, "ZStack { \(dots) }.id(\"dots\")", "HStack { \(dots) Text(\"typing\") }", "ZStack { Rect().frame(width: 9, height: 9).background(\"red\") }"] {
            XCTAssertFalse(try XCTUnwrap(settled("""
            state typing = true
            VStack { if typing { \(inside) } else { Text("done") } }
            """, animated: 0.2, [("typing", .bool(false))]).last), inside)
        }
    }

    private func pair(_ child: String, at x: Int) throws -> (Screen, Screen) {
        let source = "state x = \(x)\nZStack(alignment: .topLeading) { Media(\"screen:child\").frame(width: 200, height: 200).offset(x: x) }.frame(width: 200, height: 200)"
        let window = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        let inner = try Screen(document: LoomCompiler.compile(child), title: "", size: size, state: [:])
        window.embedded = { $0 == "screen:child" ? inner : nil }
        return (window, inner)
    }

    func testAnEmbeddedScreenOutOfSightRests() throws {
        for (x, seen) in [(0, true), (199, true), (-199, true), (200, false), (-200, false), (230, false), (900, false)] {
            let (window, child) = try pair("state color = \"red\"\n\(dots)", at: x)
            for step in 0..<30 { window.frame(size, scale: 1, time: Double(step) / 60) }
            XCTAssertEqual(child.awaited != nil, seen, "\(x)")
            XCTAssertEqual(child.painted, seen ? 30 : abs(x) < 260 ? 1 : 0, "\(x)")
        }
    }

    func testAnEmbeddedScreenOutOfSightStillTakesChanges() throws {
        let (window, child) = try pair("state name = \"a\"\nText(name).id(\"name\")", at: 200)
        func text() -> String? { child.session.layout(in: size).first { $0.style.id == "name" }?.style.text }
        window.frame(size, scale: 1, time: 0)
        for step in 1..<9 {
            child.runtime.set("name", .string("\(step)"))
            window.frame(size, scale: 1, time: Double(step))
            window.frame(size, scale: 1, time: Double(step) + 0.5)
            XCTAssertEqual(child.painted, step + 1)
            XCTAssertEqual(text(), "\(step)")
        }
        window.runtime.set("x", .double(0))
        window.frame(size, scale: 1, time: 10)
        window.frame(size, scale: 1, time: 11)
        XCTAssertEqual(child.painted, 11)
    }
}
