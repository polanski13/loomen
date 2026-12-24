@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class TouchTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)
    private var events: [String] = []

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        events = []
        screen.emitted = { [unowned self] name, args in
            events.append(([name] + args.map(\.text)).joined(separator: " "))
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private let list = """
    ScrollView { VStack(spacing: 0) { for row in range(20) key row {
        Rect().frame(width: 200, height: 50).onTap { emit("tap", row) }.onHover { emit("hover", row, hovering) }
    } } }.frame(width: 200, height: 200)
    """

    private func list(_ screen: Screen) throws -> Element { try XCTUnwrap(screen.claimant(CGPoint(x: 100, y: 100))) }

    func testAFingerScrollsTheListExactlyAsFarAsItMoves() throws {
        let screen = try open(list), p = CGPoint(x: 100, y: 100), scroll = try list(screen)
        XCTAssertEqual(Screen.Claim(rawValue: screen.touch(.ask, p)), .vertical)
        _ = screen.touch(.begin, p)
        screen.down(p, button: 0, clicks: 1, modifiers: 0)
        _ = screen.touch(.abandon, p)
        for i in 1...10 {
            screen.frame(size, scale: 1, time: Double(i) / 60)
            XCTAssertEqual(screen.touch(.move, p, dy: -13), 1)
        }
        XCTAssertEqual(scroll.scrollOffset.y, 130)
        XCTAssertEqual(screen.touch(.end, p), 1)
        _ = screen.touch(.settle, p)
        screen.up(p, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(events, [])
    }

    func testATapReachesTheRowAndLeavesNoHover() throws {
        let screen = try open(list), p = CGPoint(x: 100, y: 120)
        _ = screen.touch(.ask, p)
        screen.down(p, button: 0, clicks: 1, modifiers: 0)
        screen.up(p, button: 0, clicks: 1, modifiers: 0)
        _ = screen.touch(.settle, p)
        XCTAssertEqual(events, ["tap 2"])
        screen.touching = false
        screen.move(p, held: false)
        XCTAssertEqual(events, ["tap 2", "hover 2 true"])
    }

    func testTheEdgeFollowsTheFingerAndComesBack() throws {
        let screen = try open(list), p = CGPoint(x: 100, y: 100), scroll = try list(screen)
        _ = screen.touch(.ask, p)
        _ = screen.touch(.begin, p)
        for i in 1...10 {
            screen.frame(size, scale: 1, time: Double(i) / 60)
            _ = screen.touch(.move, p, dy: 10)
        }
        let pulled = screen.painter.stretch.offset(scroll, at: 10.0 / 60)
        XCTAssertEqual(pulled, -Stretch.shown(100, in: 200, Stretch.finger), accuracy: 0.5)
        screen.frame(size, scale: 1, time: 3)
        XCTAssertEqual(screen.painter.stretch.offset(scroll, at: 3), pulled)
        for i in 1...10 {
            screen.frame(size, scale: 1, time: 3 + Double(i) / 60)
            _ = screen.touch(.move, p, dy: -10)
        }
        XCTAssertEqual(screen.painter.stretch.offset(scroll, at: 3.2), 0, accuracy: 0.5)
        XCTAssertEqual(scroll.scrollOffset.y, 0)
        for _ in 1...5 { _ = screen.touch(.move, p, dy: 20) }
        XCTAssertEqual(screen.touch(.end, p), 0)
        screen.frame(size, scale: 1, time: 5)
        XCTAssertEqual(screen.painter.stretch.offset(scroll, at: 5), 0)
        XCTAssertFalse(screen.painter.stretch.active(at: 5))
    }

    func testAFlickAtTheEdgeBouncesOnceAndTellsThePageToStop() throws {
        let screen = try open(list), p = CGPoint(x: 100, y: 100), scroll = try list(screen)
        scroll.scrollOffset.y = 60
        _ = screen.touch(.begin, p)
        _ = screen.touch(.end, p)
        var speed = 40.0, frame = 1, most = 0.0
        while screen.touch(.move, p, dy: speed) == 1, frame < 120 {
            screen.frame(size, scale: 1, time: Double(frame) / 60)
            most = max(most, -screen.painter.stretch.offset(scroll, at: Double(frame) / 60))
            (speed, frame) = (speed * 0.967, frame + 1)
        }
        XCTAssertLessThan(frame, 40)
        for later in 0..<60 {
            let time = Double(frame + later) / 60
            screen.frame(size, scale: 1, time: time)
            most = max(most, -screen.painter.stretch.offset(scroll, at: time))
        }
        XCTAssertGreaterThan(most, 5)
        XCTAssertLessThan(most, 60)
        XCTAssertEqual(screen.painter.stretch.offset(scroll, at: 10), 0)
    }

    func testWhatAFingerCanDoAtAPoint() throws {
        let screen = try open("""
        state value = 0.5
        state text = ""
        VStack(spacing: 0) {
            Slider(value: $value).frame(width: 200, height: 40)
            TextField("Name", text: $text).frame(width: 200, height: 40)
            ScrollView(.horizontal) { HStack { Rect().frame(width: 900, height: 40) } }.frame(width: 200, height: 40)
            Rect().frame(width: 200, height: 40).onScroll { emit("scroll", dx, dy) }
            Rect().frame(width: 200, height: 40)
        }.frame(width: 200, height: 200)
        """)
        let claims = [20, 60, 100, 140, 180].map { Screen.Claim(rawValue: screen.touch(.ask, CGPoint(x: 100, y: $0))) }
        XCTAssertEqual(claims, [.grabs, .waits, .horizontal, [.vertical, .horizontal, .free], []])
        XCTAssertEqual(screen.touch(.move, CGPoint(x: 100, y: 140), dx: 3, dy: 4), 1)
        XCTAssertEqual(events, ["scroll 3 4"])
        XCTAssertEqual(screen.touch(.move, CGPoint(x: 100, y: 180), dx: 3, dy: 4), 0)
    }

    func testALongHoldOpensTheMenuInsteadOfATap() throws {
        let screen = try open("""
        VStack(spacing: 0) {
            Rect().frame(width: 200, height: 100).onMenu { emit("menu") }.onTap { emit("tap") }
            Rect().frame(width: 200, height: 100).onTap { emit("tap") }
        }.frame(width: 200, height: 200)
        """)
        for (y, held, heard) in [(50, UInt32(1), ["menu"]), (150, 0, ["tap"])] {
            events = []
            let p = CGPoint(x: 100, y: y)
            screen.down(p, button: 0, clicks: 1, modifiers: 0)
            XCTAssertEqual(screen.touch(.hold, p), held)
            screen.up(p, button: 0, clicks: 1, modifiers: 0)
            XCTAssertEqual(events, heard)
        }
    }
}

private extension Screen {
    func claimant(_ p: CGPoint) -> Element? { trail(p).map(\.element).first { $0.kind == .scroll } }
}
