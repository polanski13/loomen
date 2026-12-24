@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class DeliverTests: XCTestCase {
    private let source = """
    import time
    state fed = 0 from time.tick(60000, 0, 0, false)
    state plain = 0
    state heard = []
    on change(slot) { heard = heard + [slot] }
    Text("\\(fed) \\(plain)")
    """

    private func open() throws -> Screen {
        try Screen(document: LoomCompiler.compile(source), title: "", size: CGSize(width: 100, height: 20), state: [:])
    }

    func testAValueFromTheHostReachesTheChangeHandlerOfASource() throws {
        let screen = try open()
        screen.deliver("fed", 5)
        XCTAssertEqual(screen.runtime.value(of: "heard"), ["fed"])
        screen.deliver("fed", 5)
        XCTAssertEqual(screen.runtime.value(of: "heard"), ["fed"], "the same value is not a change")
    }

    func testAPlainSlotIsSetQuietly() throws {
        let screen = try open()
        screen.deliver("plain", 5)
        XCTAssertEqual(screen.runtime.value(of: "plain"), 5)
        XCTAssertEqual(screen.runtime.value(of: "heard"), [])
        screen.deliver("missing", 5)
    }
}
