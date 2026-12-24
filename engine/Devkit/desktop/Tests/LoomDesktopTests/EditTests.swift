@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class EditTests: XCTestCase {
    private let old: Value = .record(["head": 1, "gone": true, "rest": .list(["a", "b", "c", "d"])])

    func testOnlyTheChangedPartsAreReplaced() {
        let edit: Value = .list([2, .record(["head": .list([1, 5]), "rest": .list([3, .list([.list(["x"]), .list([2, 2]), .list([0, 1])])])]), .list(["gone"])])
        XCTAssertEqual(Edit.apply(edit, to: old), .record(["head": 5, "rest": .list(["x", "c", "d", "a"])]))
        XCTAssertEqual(Edit.apply(.list([0]), to: old), old)
    }

    func testAnEditThatDoesNotFitIsRefused() {
        let pieces: [Value] = [.list([-1, 1]), .list([3, 2]), .list([0, 0]), .list([5, 1]), .list([0, .int(.max)]), .list([.int(.max), 1]), .list([]), "a", .list([0, 1, 2])]
        for piece in pieces { XCTAssertNil(Edit.apply(.list([3, .list([piece])]), to: .list(["a", "b", "c", "d"])), "\(piece)") }
        for edit: Value in [.null, .list([]), .list([9]), .list([0, 1]), .list([1]), .list([3, 5]), .list([2, .record([:]), .list([5])]), .list([2, .record(["head": .list([3, .list([])])]), .list([])])] {
            XCTAssertNil(Edit.apply(edit, to: old), "\(edit)")
        }
    }

    func testAnEditFollowsTheLastGivenValueAndIsRefusedWithoutOne() throws {
        let screen = try Screen(document: LoomCompiler.compile("state rows = []\nText(\"\\(count(rows))\")"), title: "", size: CGSize(width: 100, height: 20), state: [:])
        XCTAssertFalse(screen.amend("rows", .list([0])))
        screen.give("rows", .list(["a", "b"]))
        XCTAssertTrue(screen.amend("rows", .list([3, .list([.list([1, 1]), .list(["c"])])])))
        XCTAssertEqual(screen.runtime.value(of: "rows"), .list(["b", "c"]))
        XCTAssertFalse(screen.amend("rows", .list([3, .list([.list([4, 1])])])))
        XCTAssertEqual(screen.runtime.value(of: "rows"), .list(["b", "c"]))
    }
}
