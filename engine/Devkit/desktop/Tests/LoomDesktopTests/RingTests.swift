@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class RingTests: XCTestCase {
    private let size = CGSize(width: 300, height: 200)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func ring(_ screen: Screen, _ label: String) throws -> Access.Node {
        let nodes = screen.accessNodes(), node = try XCTUnwrap(nodes.first { $0.label == label })
        screen.described = Dictionary(nodes.map { (Screen.Described(id: $0.id, part: $0.part), $0) }, uniquingKeysWith: { first, _ in first })
        screen.ring(node.id, part: node.part)
        return node
    }

    func testRingStandsAroundTheViewAsOnTheMac() throws {
        let screen = try open("""
        VStack {
            Rect().frame(width: 80, height: 30).cornerRadius(10).onTap { emit("a") }.accessibilityLabel("Soft")
            Rect().frame(width: 80, height: 12).cornerRadius(40).onTap { emit("b") }.accessibilityLabel("Round")
            Rect().frame(width: 80, height: 30).onTap { emit("c") }.accessibilityLabel("Square")
        }
        """)
        for (label, radius) in [("Soft", 13.0), ("Round", 9), ("Square", 4)] {
            let node = try ring(screen, label), found = try XCTUnwrap(screen.ringFrame(in: size))
            XCTAssertEqual(found.ring, node.frame.insetBy(dx: -3, dy: -3), label)
            XCTAssertEqual(found.radius, radius, label)
        }
        screen.unring()
        XCTAssertNil(screen.ringFrame(in: size))
    }

    func testRingGoesWithItsScrollAndHidesOutside() throws {
        let screen = try open("""
        ScrollView { VStack(spacing: 0) { for i in range(20) key i { Rect().fillWidth().frame(height: 40).onTap { emit("x") }.accessibilityLabel("Row \\(i)") } } }.frame(height: 100)
        """)
        _ = try ring(screen, "Row 1")
        let before = try XCTUnwrap(screen.ringFrame(in: size))
        let scroll = try XCTUnwrap(screen.ringed.flatMap { row in sequence(first: row, next: { $0.parent }).first { $0.kind == .scroll } })
        scroll.scrollOffset.y = 30
        XCTAssertEqual(try XCTUnwrap(screen.ringFrame(in: size)).ring.minY, before.ring.minY - 30)
        XCTAssertEqual(before.port, screen.window(scroll).bounds(CGRect(origin: .zero, size: scroll.frame.size)).insetBy(dx: -3, dy: -3).intersection(CGRect(origin: .zero, size: size)))
        scroll.scrollOffset.y = 200
        XCTAssertNil(screen.ringFrame(in: size))
    }

    func testTabOrderSkipsWhatAsksToBeSkipped() throws {
        let screen = try open("""
        VStack {
            Button("One") { emit("1") }
            Button("Two") { emit("2") }.focusable(false)
            HStack { Button("Three") { emit("3") } }.focusable(false)
            Button("Four") { emit("4") }.disabled(true)
            Text("Words")
        }
        """)
        let tabbed = screen.accessNodes().filter { $0.allowed.contains(.tab) }.map(\.label)
        XCTAssertEqual(tabbed.filter { $0 != "Four" }, ["One"])
    }
}

final class ReaderTabTests: XCTestCase {
    func testTabsOfABarAreReadAndPressed() throws {
        let document = try LoomCompiler.compile("""
        meta tabGroup = "tabs"
        meta tabGroupState = "group"
        state group = ["selected": 0]
        state told = -1
        on tabSelect(index, dragged) { told = index; group = ["selected": index] }
        VStack {
            HStack(spacing: 0) {
                for name, i in ["Chats", "Calls", "Settings"] key name {
                    ZStack { Text(name) }.frame(width: 80, height: 40).id("tabs.item." + name).accessibility(name, role: "radioButton", value: i == group.selected)
                }
            }.id("tabs").accessibility("Tabs", role: "tabGroup")
            Text("Faded").opacity(0)
            Text("Chosen \\(told)")
        }
        """)
        let screen = try Screen(document: document, title: "", size: CGSize(width: 300, height: 200), state: [:])
        screen.painter.tabs = Tabs(document)
        func show(_ time: Double) { screen.frame(CGSize(width: 300, height: 200), scale: 1, time: time) }
        show(0)
        var nodes = screen.accessNodes()
        XCTAssertEqual(nodes.map(\.label), ["Tabs", "Chats", "Calls", "Settings", "Chosen -1"])
        XCTAssertEqual(nodes.map(\.on), [nil, true, false, false, nil])
        XCTAssertTrue(nodes[2].allowed.isSuperset(of: [.press, .tab]))
        screen.perform(nodes[2], .press, value: .nan, text: "")
        show(1)
        nodes = screen.accessNodes()
        XCTAssertEqual(nodes.map(\.on), [nil, false, true, false, nil])
        XCTAssertEqual(nodes.last?.label, "Chosen 1")
    }
}
