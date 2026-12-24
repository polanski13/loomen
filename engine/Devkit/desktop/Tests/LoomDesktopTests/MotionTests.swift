@testable import LoomDesktop
import LoomCompiler
import LoomCore
import LoomCoreAnimation
import XCTest

final class MotionTests: XCTestCase {
    private let size = CGSize(width: 300, height: 200)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func shown(_ screen: Screen, _ id: String) throws -> Shown {
        var found: Shown?
        let root = screen.session.layout(in: size)
        if root.style.id == id { return try XCTUnwrap(root.renderObject as? Shown, id) }
        root.forEachDescendant { if $0.style.id == id { found = $0.renderObject as? Shown } }
        return try XCTUnwrap(found, id)
    }

    private func set(_ screen: Screen, _ name: String, _ value: Value, at time: Double) {
        screen.runtime.set(name, value)
        screen.frame(size, scale: 1, time: time)
    }

    func testAChangeWithoutAnimationLandsAtOnce() throws {
        let screen = try open("state x = 0\nZStack { Rect().frame(width: 10, height: 10).offset(x: x).id(\"box\") }")
        set(screen, "x", .double(80), at: 1)
        XCTAssertEqual(try shown(screen, "box").now.pose.x, 80)
        XCTAssertFalse(try shown(screen, "box").animated)
    }

    func testOwnAnimationFollowsItsCurveAndEndsOnTheModel() throws {
        let screen = try open("state x = 0\nZStack { Rect().frame(width: 10, height: 10).offset(x: x).animation(duration: 0.4, curve: \"easeOut\").id(\"box\") }")
        set(screen, "x", .double(80), at: 1)
        let curve = LoomCurve(kind: .timing("easeOut"), duration: 0.4, delay: 0)
        for step in stride(from: 0.0, through: 0.4, by: 0.05) {
            screen.frame(size, scale: 1, time: 1 + step)
            XCTAssertEqual(try shown(screen, "box").now.pose.x, 80 * curve.progress(at: step), accuracy: 0.01)
        }
        screen.frame(size, scale: 1, time: 1.5)
        XCTAssertEqual(try shown(screen, "box").now.pose.x, 80)
        XCTAssertFalse(try shown(screen, "box").animated)
    }

    func testAnInterruptedAnimationContinuesFromWhereItIs() throws {
        let screen = try open("state x = 0\nZStack { Rect().frame(width: 10, height: 10).offset(x: x).animation(duration: 1, curve: \"linear\").id(\"box\") }")
        set(screen, "x", .double(100), at: 1)
        screen.frame(size, scale: 1, time: 1.4)
        let middle = try shown(screen, "box").now.pose.x
        XCTAssertEqual(middle, 40, accuracy: 0.01)
        set(screen, "x", .double(0), at: 1.4)
        XCTAssertEqual(try shown(screen, "box").now.pose.x, middle, accuracy: 0.01)
        screen.frame(size, scale: 1, time: 1.9)
        XCTAssertEqual(try shown(screen, "box").now.pose.x, middle / 2, accuracy: 0.01)
    }

    func testRandomInterruptionsStayBetweenTheEndsAndLand() throws {
        let screen = try open("state x = 0\nstate o = 1\nZStack { Rect().frame(width: 10, height: 10).offset(x: x).opacity(o).animation(duration: 0.3, curve: \"easeInOut\").id(\"box\") }")
        var random = SystemRandomNumberGenerator(), time = 1.0, last = 0.0
        for _ in 0..<400 {
            time += Double.random(in: 0.001...0.2, using: &random)
            if Bool.random(using: &random) {
                last = Double(Int.random(in: 0...100, using: &random))
                set(screen, "x", .double(last), at: time)
                set(screen, "o", .double(last / 100), at: time)
            } else {
                screen.frame(size, scale: 1, time: time)
            }
            let now = try shown(screen, "box").now
            XCTAssert((-0.001...100.001).contains(now.pose.x) && (-0.001...1.001).contains(now.tone.x), "\(now.pose.x) \(now.tone.x)")
        }
        screen.frame(size, scale: 1, time: time + 1)
        screen.frame(size, scale: 1, time: time + 2)
        XCTAssertEqual(try shown(screen, "box").now.pose.x, last)
        XCTAssertFalse(try shown(screen, "box").animated)
    }

    func testANewViewFadesInAndAnOldOneFadesOut() throws {
        let screen = try open("state on = false\nVStack { Text(\"a\"); if on { Rect().frame(width: 10, height: 10).transition(\"fade/0.2/linear|fade/0.2/linear\").id(\"box\") } }.id(\"all\")")
        set(screen, "on", .bool(true), at: 1)
        screen.frame(size, scale: 1, time: 1.1)
        let box = try shown(screen, "box")
        XCTAssertEqual(box.extra.opacity, 0.5, accuracy: 0.01)
        screen.frame(size, scale: 1, time: 1.3)
        XCTAssertEqual(box.extra.opacity, 1)
        set(screen, "on", .bool(false), at: 2)
        XCTAssertEqual(try shown(screen, "all").ghosts.count, 1)
        screen.frame(size, scale: 1, time: 2.1)
        XCTAssertEqual(box.extra.opacity, 0.5, accuracy: 0.01)
        screen.frame(size, scale: 1, time: 2.3)
        XCTAssertEqual(try shown(screen, "all").ghosts.count, 0)
    }

    func testAViewWithoutATransitionComesAndGoesAtOnce() throws {
        let screen = try open("state on = false\nVStack { Text(\"a\"); if on { Rect().frame(width: 10, height: 10).id(\"box\") } }.id(\"all\")")
        set(screen, "on", .bool(true), at: 1)
        XCTAssertFalse(try shown(screen, "box").animated)
        XCTAssertEqual(try shown(screen, "box").extra.opacity, 1)
        set(screen, "on", .bool(false), at: 2)
        XCTAssertEqual(try shown(screen, "all").ghosts.count, 0)
    }

    func testResizeLandsWithoutAnimation() throws {
        let screen = try open("HStack { Spacer(); Rect().frame(width: 10, height: 10).animation(duration: 1, curve: \"linear\").id(\"box\") }.fillWidth()")
        screen.frame(CGSize(width: 400, height: 200), scale: 1, time: 1)
        XCTAssertFalse(try shown(screen, "box").animated)
        XCTAssertEqual(try shown(screen, "box").now.frame.x, 390)
    }

    func testRowsKeepTheirPlaceWhileTheListScrolls() throws {
        let screen = try open("state rows = range(0, 50)\nList(spacing: 0) { for i in rows { Text(\"\\(i)\").frame(width: 200, height: 40).animation(duration: 1, curve: \"linear\").id(\"row\\(i)\") } }.fillWidth().fillHeight()")
        screen.scroll(CGPoint(x: 50, y: 50), dx: 0, dy: -30, precise: true)
        screen.frame(size, scale: 1, time: 1)
        XCTAssertFalse(try shown(screen, "row2").animated)
    }

    func testKeyframesFollowTheirTimes() {
        let frames = LoomKeyframes(values: ["x": [0, 10, 0]], duration: 2, timing: .named("linear"))
        XCTAssertEqual(Motions.sample(frames, "x", [0, 10, 0], at: 0.25), 5, accuracy: 0.001)
        XCTAssertEqual(Motions.sample(frames, "x", [0, 10, 0], at: 0.5), 10, accuracy: 0.001)
        XCTAssertEqual(Motions.sample(frames, "x", [0, 10, 0], at: 1), 0, accuracy: 0.001)
        XCTAssertNil(Motions.phase(frames, 2.1))
    }

    func testTransitionTextIsReadLikeOnTheMac() {
        let side = Side(appearing: "softGrow@0.4/0.4/spring+x12+below|softShrink@0.3/0.18/easeIn")
        XCTAssertEqual(side.name, "softGrow")
        XCTAssertEqual(side.scale, 0.4)
        XCTAssertEqual(side.duration, 0.4)
        XCTAssertEqual(side.curve, "spring")
        XCTAssertEqual(side.shift?.x, 12)
        XCTAssertTrue(side.below)
        XCTAssertEqual(Side(leaving: "softGrow@0.4|softShrink@0.3/0.18/easeIn")?.scale, 0.3)
        XCTAssertNil(Side(leaving: "fade"))
        XCTAssertNil(Side(leaving: "fade|"))
        XCTAssertEqual(Side(leaving: "none")?.name, "none")
    }
}
