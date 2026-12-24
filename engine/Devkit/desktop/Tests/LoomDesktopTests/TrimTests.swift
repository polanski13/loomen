@testable import LoomDesktop
import LoomCore
import XCTest

final class TrimTests: XCTestCase {
    private typealias Curve = Trim.Curve

    private func length(_ pieces: [[Trim.Point]]) -> Double { pieces.reduce(0) { $0 + Curve($1[0], $1[1], $1[2], $1[3]).length } }

    func testAWholeStrokeIsLeftAlone() {
        XCTAssertNil(Trim(Trim.lanes(.null)))
        XCTAssertNil(Trim(Trim.lanes(.record(["start": .int(0), "end": .int(1)]))))
        XCTAssertEqual(Trim(Trim.lanes(.double(0.25)))?.end, 0.25)
        XCTAssertEqual(Trim(Lanes(-1, 7, 0, 0))?.start, 0)
    }

    func testAPartOfALineStartsAndEndsWhereItShould() throws {
        let trim = try XCTUnwrap(Trim(Lanes(0.25, 0.75, 0, 0)))
        let pieces = trim.pieces([Curve(from: (0, 0), to: (10, 0)), Curve(from: (10, 0), to: (10, 10))])
        XCTAssertEqual(pieces.count, 2)
        XCTAssertEqual(pieces[0][0].x, 5, accuracy: 1e-9)
        XCTAssertEqual(pieces[0][3].x, 10, accuracy: 1e-9)
        XCTAssertEqual(pieces[1][3].y, 5, accuracy: 1e-9)
    }

    func testNothingIsLeftWhenTheEndComesFirst() throws {
        XCTAssertTrue(try XCTUnwrap(Trim(Lanes(0.6, 0.4, 0, 0))).pieces([Curve(from: (0, 0), to: (10, 0))]).isEmpty)
        XCTAssertTrue(try XCTUnwrap(Trim(Lanes(0.4, 0.4, 0, 0))).pieces([Curve(from: (0, 0), to: (10, 0))]).isEmpty)
        XCTAssertTrue(try XCTUnwrap(Trim(Lanes(0.1, 0.4, 0, 0))).pieces([]).isEmpty)
    }

    func testRandomCurvesKeepTheirShareOfTheLength() throws {
        var random = SystemRandomNumberGenerator()
        func number(_ limit: Double) -> Double { Double.random(in: -limit...limit, using: &random) }
        for _ in 0..<400 {
            let curves = (0..<Int.random(in: 1...5, using: &random)).map { _ in Curve((number(50), number(50)), (number(50), number(50)), (number(50), number(50)), (number(50), number(50))) }
            let a = Double.random(in: 0...1, using: &random), b = Double.random(in: 0...1, using: &random), whole = curves.reduce(0) { $0 + $1.length }
            guard let trim = Trim(Lanes(min(a, b), max(a, b), 0, 0)) else { continue }
            XCTAssertEqual(length(trim.pieces(curves)), whole * abs(a - b), accuracy: whole * 0.02 + 0.01)
        }
    }
}
