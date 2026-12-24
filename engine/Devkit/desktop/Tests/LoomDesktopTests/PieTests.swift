@testable import LoomDesktop
import LoomCore
import XCTest

final class PieTests: XCTestCase {
    private func slices(_ counts: [Int64]) -> [Pie.Slice] { counts.enumerated().map { Pie.Slice(id: "s\($0)", count: $1) } }

    func testItReadsOnlyWhatItCanDraw() {
        let value = Value.list([.record(["id": .string("a"), "count": .int(3)]), .string("no"), .record(["count": .double(.nan)]), .record(["count": .double(1e300)]), .record(["count": .int(-5)])])
        XCTAssertEqual(Pie.read(value).map(\.count), [3, 0, Pie.most, 0])
        XCTAssertEqual(Pie.read(value).map(\.id), ["a", "2", "3", "4"])
        XCTAssertEqual(Pie.read(.null), [])
        XCTAssertEqual(Pie.read(.list(Array(repeating: .record([:]), count: 9000))).count, Pie.limit)
    }

    func testItStartsEvenAndEndsAtTheRealShares() {
        var pie = Pie()
        pie.show(slices([10, 30, 60]), at: 5)
        XCTAssertTrue(pie.live)
        let first = pie.wedges.map(\.share)
        XCTAssertEqual(first.max()! - first.min()!, 0, accuracy: 0.05)
        pie.advance(to: 8)
        XCTAssertFalse(pie.live)
        XCTAssertEqual(pie.wedges.map(\.percent), [10, 30, 60])
    }

    func testAnEmptyPieHasNoWedges() {
        var pie = Pie()
        pie.show(slices([0, 0]), at: 0)
        XCTAssertEqual(pie.wedges, [])
        XCTAssertFalse(pie.live)
        pie.show([], at: 1)
        XCTAssertEqual(pie.wedges, [])
    }

    func testRandomPiesCloseTheCircleAtEveryMoment() {
        var random = SystemRandomNumberGenerator(), pie = Pie(), time = 0.0
        for _ in 0..<300 {
            let counts = (0..<Int.random(in: 0...12, using: &random)).map { _ in Int64.random(in: 0...(Bool.random(using: &random) ? 100 : Pie.most), using: &random) }
            pie.show(slices(counts), at: time)
            for _ in 0..<6 {
                time += Double.random(in: 0...0.8, using: &random)
                pie.advance(to: time)
                let wedges = pie.wedges
                guard let first = wedges.first, let last = wedges.last else { continue }
                XCTAssertEqual(first.from, .pi / 3)
                XCTAssertEqual(last.to - first.from, 2 * .pi, accuracy: 1e-9)
                for (a, b) in zip(wedges, wedges.dropFirst()) { XCTAssertEqual(a.to, b.from) }
                for wedge in wedges where wedge.share < 1 {
                    XCTAssertTrue(wedge.holds((wedge.from + wedge.to) / 2, margin: 0))
                    XCTAssertFalse(wedge.holds((wedge.from + wedge.to) / 2 + .pi, margin: 0) && wedge.share < 0.5)
                }
            }
            time += 20
            pie.advance(to: time)
            XCTAssertEqual(slices(counts).map(pie.shown), counts)
            XCTAssertFalse(pie.live)
        }
    }

    func testDustStaysBetweenTheHoleAndTheRim() {
        for age in stride(from: 0.0, to: 400, by: 0.73) {
            let specks = PieDust.specks(age)
            XCTAssertEqual(specks.count, 24)
            for speck in specks {
                XCTAssertTrue((PieDust.inner...110.001).contains(speck.distance))
                XCTAssertTrue((0.1..<0.4).contains(speck.alpha))
                XCTAssertTrue((0.11...0.22).contains(speck.scale))
            }
        }
    }
}
