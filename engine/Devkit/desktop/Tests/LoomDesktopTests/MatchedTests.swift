@testable import LoomDesktop
import LoomCompiler
import LoomCore
import LoomCoreAnimation
import XCTest

final class MatchedTests: XCTestCase {
    private let size = CGSize(width: 300, height: 200)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        for step in 0..<3 { screen.frame(size, scale: 1, time: Double(step) / 60) }
        return screen
    }

    private func shown(_ screen: Screen, _ id: String) throws -> Shown {
        var found: Shown?
        screen.session.layout(in: size).forEachDescendant { if $0.style.id == id { found = $0.renderObject as? Shown } }
        return try XCTUnwrap(found, id)
    }

    private func same(_ a: CGRect, _ b: CGRect, _ note: String = "", line: UInt = #line) {
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.width, b.width), (a.height, b.height)] { XCTAssertEqual(x, y, accuracy: 0.01, note, line: line) }
    }

    private let pair = """
    state open = false
    on flip() { withAnimation(0.4) { open = !open } }
    on jump() { open = !open }
    ZStack(alignment: .topLeading) {
        if !open { VStack { Rect().frame(width: 20, height: 10).matchedGeometry("box").id("small") }.padding(30) }
        if open { VStack { Rect().frame(width: 100, height: 80).matchedGeometry("box").id("large") }.padding(60).id("sheet") }
    }.fill()
    """

    func testAnElementFliesFromTheOneItReplaces() throws {
        let screen = try open(pair), old = try shown(screen, "small"), from = old.spot
        same(from, CGRect(x: 30, y: 30, width: 20, height: 10))
        screen.runtime.handle("flip", [])
        screen.frame(size, scale: 1, time: 1)
        let new = try shown(screen, "large"), curve = LoomCurve(kind: .timing("default"), duration: 0.4, delay: 0)
        XCTAssertTrue(old.replaced)
        for step in stride(from: 0.0, through: 0.4, by: 0.05) {
            screen.frame(size, scale: 1, time: 1 + step)
            let part = curve.progress(at: step)
            same(new.spot, CGRect(x: 30 + 30 * part, y: 30 + 30 * part, width: 20 + 80 * part, height: 10 + 70 * part))
            XCTAssertEqual(new.extra.opacity, 1)
        }
        screen.frame(size, scale: 1, time: 1.5)
        same(new.spot, CGRect(x: 60, y: 60, width: 100, height: 80))
        XCTAssertFalse(new.animated)
    }

    func testARaisedElementInsideALoopIsDrawnLast() throws {
        let screen = try open("ZStack { for i in range(4) key i { VStack { Text(\"\\(i)\") }.zIndex(i == 1 ? 1 : 0).id(\"card-\\(i)\") } }.fill()")
        var loop: Element?
        screen.session.layout(in: size).forEachDescendant { if $0.children.count == 4 { loop = $0 } }
        func name(_ e: Element) -> String { e.style.id.isEmpty ? e.children.map(name).joined() : e.style.id }
        XCTAssertEqual(Painter.children(try XCTUnwrap(loop)).map(name), ["card-0", "card-2", "card-3", "card-1"])
    }

    func testWithoutAnimationNothingFlies() throws {
        let screen = try open(pair)
        screen.runtime.handle("jump", [])
        screen.frame(size, scale: 1, time: 1)
        same(try shown(screen, "large").spot, CGRect(x: 60, y: 60, width: 100, height: 80))
        XCTAssertFalse(try shown(screen, "large").animated)
    }

    func testAFlightTurnedBackStartsWhereItIs() throws {
        let screen = try open(pair)
        screen.runtime.handle("flip", [])
        for step in 0...6 { screen.frame(size, scale: 1, time: 1 + Double(step) / 40) }
        let half = try shown(screen, "large").spot
        XCTAssertGreaterThan(half.width, 21)
        XCTAssertLessThan(half.width, 99)
        screen.runtime.handle("flip", [])
        screen.frame(size, scale: 1, time: 1.15)
        same(try shown(screen, "small").spot, half)
        screen.frame(size, scale: 1, time: 2)
        same(try shown(screen, "small").spot, CGRect(x: 30, y: 30, width: 20, height: 10))
    }

    func testOtherElementsStillFadeIn() throws {
        let screen = try open(pair.replacingOccurrences(of: "matchedGeometry(\"box\").id(\"large\")", with: "matchedGeometry(\"other\").id(\"large\")"))
        let old = try shown(screen, "small")
        screen.runtime.handle("flip", [])
        screen.frame(size, scale: 1, time: 1)
        XCTAssertFalse(old.replaced)
        XCTAssertLessThan(try shown(screen, "sheet").extra.opacity, 0.1)
        XCTAssertFalse(try shown(screen, "large").animated)
    }

    func testTheStartIsTakenFromTheWindowInRandomLayouts() throws {
        var state: UInt64 = 5
        func random(_ most: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(state >> 33) % most
        }
        for round in 0..<60 {
            let (left, top, pad, inner) = (random(60), random(40), random(40), random(30))
            let (wide, tall, large, high) = (10 + random(60), 10 + random(60), 10 + random(120), 10 + random(120)), scrolled = random(300)
            let screen = try open("""
            state open = false
            on flip() { withAnimation(0.3) { open = !open } }
            ZStack(alignment: .topLeading) {
                ScrollView {
                    VStack(spacing: 0, alignment: .leading) {
                        Rect().frame(width: 20, height: 200)
                        VStack(alignment: .leading) { if !open { Rect().frame(width: \(wide), height: \(tall)).matchedGeometry("box").id("small") } }.frame(height: 70).padding(leading: \(left), top: \(top))
                        Rect().frame(width: 20, height: 600)
                    }
                }.fill().id("list")
                if open { VStack { Rect().frame(width: \(large), height: \(high)).matchedGeometry("box").id("large").margin(\(inner)) }.padding(\(pad)).id("sheet") }
            }.fill()
            """)
            screen.scroll(CGPoint(x: 150, y: 100), dx: 0, dy: Double(-scrolled), precise: true)
            for step in 1...4 { screen.frame(size, scale: 1, time: Double(step) / 10) }
            let old = try shown(screen, "small"), from = old.spot
            guard old.seen else { continue }
            screen.runtime.handle("flip", [])
            screen.frame(size, scale: 1, time: 1)
            let new = try shown(screen, "large")
            same(new.spot, from, "round \(round)")
            screen.frame(size, scale: 1, time: 2)
            same(new.spot, CGRect(x: pad + inner, y: pad + inner, width: large, height: high), "round \(round)")
        }
    }
}
