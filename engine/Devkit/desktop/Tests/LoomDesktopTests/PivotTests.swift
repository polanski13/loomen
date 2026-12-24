import LoomCore
@testable import LoomDesktop
import XCTest

final class PivotTests: XCTestCase {
    private func moved(_ x: Double, _ y: Double, _ pivot: SIMD2<Double>, rotation: Double = 0, scale: (x: Double, y: Double) = (1, 1), offset: (x: Double, y: Double) = (0, 0)) -> CGPoint {
        Pivot.place(pivot, Lanes(10, 20, 100, 40), rotation: rotation, scale: scale, offset: offset).apply(CGPoint(x: x, y: y))
    }

    func testEveryNamedPointIsKnown() {
        let points: [(Value, SIMD2<Double>)] = [("leading", [0, 0.5]), ("trailing", [1, 0.5]), ("top", [0.5, 0]), ("bottom", [0.5, 1]), ("topLeading", [0, 0]), ("topTrailing", [1, 0]),
                                               ("bottomLeading", [0, 1]), ("bottomTrailing", [1, 1]), ("center", [0.5, 0.5]), ("nonsense", [0.5, 0.5]), (.null, [0.5, 0.5]),
                                               (.record(["x": 0.25, "y": 0.75]), [0.25, 0.75]), (.record(["y": 1]), [0.5, 1]), (.record(["x": .double(.nan)]), [0.5, 0.5]), (.list([0, 0]), [0.5, 0.5])]
        for (value, point) in points { XCTAssertEqual(Pivot.unit(value), point) }
    }

    func testThePivotStaysWhereItIsWhileTheRestIsScaled() {
        XCTAssertEqual(moved(0, 0, [0, 0], scale: (0.5, 0.5)), CGPoint(x: 10, y: 20))
        XCTAssertEqual(moved(100, 40, [0, 0], scale: (0.5, 0.5)), CGPoint(x: 60, y: 40))
        XCTAssertEqual(moved(100, 40, [1, 1], scale: (0.5, 0.5)), CGPoint(x: 110, y: 60))
        XCTAssertEqual(moved(50, 20, Pivot.center, scale: (3, 0.1), offset: (5, 7)), CGPoint(x: 65, y: 47))
    }

    func testRotationComesBeforeAnUnevenScale() {
        let point = moved(10, 0, [0, 0], rotation: 90, scale: (2, 1))
        XCTAssertEqual(point.x, 10, accuracy: 1e-9)
        XCTAssertEqual(point.y, 30, accuracy: 1e-9)
    }

    func testRandomPivotsNeverMove() {
        var seed: UInt64 = 11
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(UInt32.max >> 1)
        }
        for _ in 0..<2000 {
            let pivot = SIMD2(next(), next())
            let point = moved(100 * pivot.x, 40 * pivot.y, pivot, rotation: next() * 720 - 360, scale: (next() * 4 - 2, next() * 4 - 2))
            XCTAssertEqual(point.x, 10 + 100 * pivot.x, accuracy: 1e-9)
            XCTAssertEqual(point.y, 20 + 40 * pivot.y, accuracy: 1e-9)
        }
    }
}
