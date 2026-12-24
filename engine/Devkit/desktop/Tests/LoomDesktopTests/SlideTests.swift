@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class SlideTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let list = """
    import scroll
    state rows = 40
    on go(id, anchor, animated, offset) { scroll.to(id, anchor, animated, offset) }
    on place(id, y, animated) { scroll.toOffset(id, y, animated) }
    on step(id, y, animated) { scroll.by(id, y, animated) }
    on show(id, gap, animated) { scroll.reveal(id, gap, animated) }
    ScrollView { VStack(spacing: 0) { for i in range(rows) key i { Rect().frame(width: 200, height: 20).id("row-\\(i)") } } }.frame(width: 200, height: 100).id("list")
    """

    private func open(_ source: String? = nil) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source ?? list), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func call(_ screen: Screen, _ name: String, _ arguments: [Value], at time: Double) -> Double? {
        XCTAssertTrue(screen.call(name, arguments))
        screen.frame(size, scale: 1, time: time)
        return screen.offset(of: "list")
    }

    func testAnchorsLandWhereTheyShould() throws {
        let screen = try open()
        XCTAssertEqual(call(screen, "go", ["row-10", "top", false, 0], at: 1), 200)
        XCTAssertEqual(call(screen, "go", ["row-10", "center", false, 0], at: 2), 160)
        XCTAssertEqual(call(screen, "go", ["row-10", "bottom", false, 0], at: 3), 120)
        XCTAssertEqual(call(screen, "go", ["row-10", "top", false, -8], at: 4), 192)
        XCTAssertEqual(call(screen, "go", ["row-12", "", false, 0], at: 5), 192, "a row that already shows does not move the list")
        XCTAssertEqual(call(screen, "go", ["row-20", "", false, 0], at: 6), 320)
        XCTAssertEqual(call(screen, "go", ["list", "bottom", false, 0], at: 7), 700)
        XCTAssertEqual(call(screen, "go", ["list", "top", false, 0], at: 8), 0)
    }

    func testTheFirstScrollMovesWithoutAName() throws {
        let screen = try open(), places: [(Double?, Double)] = [(120, 120), (9_999, 700), (-5, 0), (nil, 700), (0, 0)]
        for (at, (target, place)) in places.enumerated() {
            screen.slide.ask("", .first(target), over: 0)
            screen.frame(size, scale: 1, time: Double(at + 1))
            XCTAssertEqual(screen.offset(of: ""), place)
        }
    }

    func testOffsetsAreClampedToTheContent() throws {
        let screen = try open()
        XCTAssertEqual(call(screen, "place", ["list", 5000, false], at: 1), 700)
        XCTAssertEqual(call(screen, "step", ["list", -40, false], at: 2), 660)
        XCTAssertEqual(call(screen, "step", ["list", -4000, false], at: 3), 0)
        XCTAssertEqual(call(screen, "place", ["nothing", 50, false], at: 4), 0)
    }

    func testRevealLeavesAVisibleRowAlone() throws {
        let screen = try open()
        XCTAssertEqual(call(screen, "show", ["row-2", 10, false], at: 1), 0)
        XCTAssertEqual(call(screen, "show", ["row-9", 10, false], at: 2), 170)
    }

    func testAnAnimatedMoveFollowsTheCurveOfTheMacAndLandsExactly() throws {
        let screen = try open()
        XCTAssertEqual(call(screen, "place", ["list", 80, true], at: 1), 0)
        for step in 1...20 {
            screen.frame(size, scale: 1, time: 1 + Double(step) / 60)
            let part = LoomCurve.bezier(0.5, 1 + 0.4 / 3, 1, 1, Double(step) / 60 / Slide.seconds)
            XCTAssertEqual(try XCTUnwrap(screen.offset(of: "list")), 80 * part, accuracy: 0.001)
        }
        screen.frame(size, scale: 1, time: 1.36)
        XCTAssertEqual(screen.offset(of: "list"), 80)
        XCTAssertFalse(screen.slide.active)
    }

    func testAFarMoveStartsOneScreenAway() throws {
        let screen = try open()
        XCTAssertEqual(call(screen, "place", ["list", 600, true], at: 1), 500)
        screen.frame(size, scale: 1, time: 2)
        XCTAssertEqual(screen.offset(of: "list"), 600)
    }

    func testAWheelStopsTheMove() throws {
        let screen = try open()
        _ = call(screen, "place", ["list", 90, true], at: 1)
        screen.frame(size, scale: 1, time: 1.1)
        screen.scroll(CGPoint(x: 100, y: 50), dx: 0, dy: -1, precise: true)
        XCTAssertFalse(screen.slide.active)
    }

    func testRandomMovesStayInsideTheContent() throws {
        let screen = try open()
        var random = SystemRandomNumberGenerator(), time = 1.0
        for _ in 0..<400 {
            let animated = Value.bool(Bool.random(using: &random)), amount = Value.double(Double.random(in: -900...900, using: &random))
            let row = Value.string("row-\(Int.random(in: 0..<45, using: &random))"), anchor = Value.string(["top", "center", "bottom", "", "?"].randomElement(using: &random) ?? "")
            let calls: [(String, [Value])] = [("go", [row, anchor, animated, amount]), ("place", ["list", amount, animated]), ("step", ["list", amount, animated]), ("show", [row, amount, animated])]
            let (name, arguments) = calls[Int.random(in: 0..<calls.count, using: &random)]
            time += Double.random(in: 0...0.5, using: &random)
            let offset = try XCTUnwrap(call(screen, name, arguments, at: time))
            XCTAssertTrue((0...700).contains(offset), "\(name) \(arguments) put the list at \(offset)")
        }
    }
}
