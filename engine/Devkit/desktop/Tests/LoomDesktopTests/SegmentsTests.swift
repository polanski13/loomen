@testable import LoomDesktop
import XCTest

final class SegmentsTests: XCTestCase {
    func testRoomIsSharedEquallyWhenEveryTitleFits() {
        XCTAssertEqual(Segments.widths([40, 50, 60], room: 300, allowance: 6), [100, 100, 100])
    }

    func testALongTitleKeepsItsWidthAndTheRestShareWhatIsLeft() {
        XCTAssertEqual(Segments.widths([180, 40, 40], room: 300, allowance: 6), [180, 60, 60])
    }

    func testATightRowTakesALittleFromEveryTitle() {
        XCTAssertEqual(Segments.widths([102, 102, 102], room: 300, allowance: 6), [100, 100, 100])
    }

    func testARowThatDoesNotFitKeepsItsTitlesWhole() {
        XCTAssertEqual(Segments.widths([200, 200], room: 300, allowance: 6), [200, 200])
        XCTAssertEqual(Segments.widths([], room: 300, allowance: 6), [])
    }

    func testRandomRowsAlwaysFillTheRoomExactly() {
        var seed: UInt64 = 7
        func next(_ limit: UInt64) -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) % limit)
        }
        for _ in 0..<2000 {
            let items = (0..<Int(1 + next(7))).map { _ in 33 + next(160) + next(100) / 100 }, room = 40 + next(900).rounded()
            let widths = Segments.widths(items, room: room, allowance: 6)
            XCTAssertEqual(widths.count, items.count)
            guard items.reduce(0, +) <= room + 6 else { XCTAssertEqual(widths, items); continue }
            XCTAssertEqual(widths.reduce(0, +), room, accuracy: 1e-9)
            for (width, item) in zip(widths, items) { XCTAssertGreaterThan(width, item - 7.5) }
        }
    }

    func testThePillSitsBetweenTwoTitles() {
        let slots = [CGRect(x: 3, y: 3, width: 40, height: 34), CGRect(x: 43, y: 3, width: 80, height: 34)]
        XCTAssertEqual(Segments.frame(at: 0.5, slots: slots), CGRect(x: 23, y: 3, width: 60, height: 34))
        XCTAssertEqual(Segments.frame(at: -4, slots: slots), slots[0])
        XCTAssertEqual(Segments.frame(at: 9, slots: slots), slots[1])
        XCTAssertEqual(Segments.frame(at: .nan, slots: slots), slots[0])
        XCTAssertEqual(Segments.frame(at: 1, slots: []), .zero)
    }

    func testThePillMovesOnlyWhenAnotherTitleIsChosen() {
        let first = CGRect(x: 3, y: 3, width: 40, height: 34), second = CGRect(x: 43, y: 3, width: 80, height: 34)
        var pill = Segments()
        XCTAssertEqual(pill.show(first, position: 0, at: 0, animated: true), first)
        XCTAssertEqual(pill.show(first.offsetBy(dx: 5, dy: 0), position: 0, at: 1, animated: true), first.offsetBy(dx: 5, dy: 0), "a new width of the window does not animate")
        XCTAssertEqual(pill.show(second, position: 1, at: 2, animated: true), first.offsetBy(dx: 5, dy: 0))
        let middle = pill.show(second, position: 1, at: 2.1, animated: true)
        XCTAssertTrue(middle.minX > 8 && middle.minX < 43)
        XCTAssertEqual(pill.show(second, position: 1, at: 2.5, animated: true), second)
        XCTAssertFalse(pill.live(at: 2.5))
        XCTAssertEqual(pill.show(first, position: 0, at: 3, animated: false), first)
    }
}
