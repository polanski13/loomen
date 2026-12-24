@testable import LoomDesktop
import LoomCore
import XCTest

final class BlobTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200), spans = [0.0...0, 0.7...0.8, 0.8...0.9]

    func testWavesStayInsideTheCircleAndMoveWithoutJumps() {
        for seed in 1...200 as ClosedRange<UInt64> {
            var blob = Blob(seed: seed &* 7919), last: [[CGPoint]] = []
            for frame in 0..<180 {
                let time = Double(frame) / 60
                blob.show(spans, level: Double((frame / 13 + Int(seed)) % 5) / 4, active: true, size: size, at: time)
                let shapes = blob.waves.map { $0.points(at: time) }
                for points in shapes {
                    XCTAssertEqual(points.count, Blob.corners)
                    for point in points { XCTAssertLessThanOrEqual((point.x * point.x + point.y * point.y).squareRoot(), 100.0001) }
                }
                for (old, new) in zip(last, shapes) {
                    for (a, b) in zip(old, new) { XCTAssertLessThan(((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot(), 40) }
                }
                last = shapes
            }
        }
    }

    func testLevelFollowsTheVoiceAndRests() {
        var blob = Blob()
        blob.show(spans, level: 1, active: true, size: size, at: 0)
        XCTAssertEqual(blob.loudness(at: 0), 0)
        XCTAssertEqual(blob.loudness(at: 0.1), 1 - pow(0.9, 6), accuracy: 1e-9)
        blob.show(spans, level: 0, active: true, size: size, at: 1)
        XCTAssertLessThan(blob.loudness(at: 3), 1e-4)
    }

    func testStoppedBlobKeepsItsShape() {
        var blob = Blob()
        blob.show(spans, level: 0.5, active: true, size: size, at: 0)
        blob.show(spans, level: 0.5, active: false, size: size, at: 0.3)
        let shape = blob.waves.map { $0.points(at: 0.3) }
        blob.show(spans, level: 0.5, active: false, size: size, at: 5)
        XCTAssertEqual(blob.waves.map { $0.points(at: 5) }, shape)
    }

    func testCurvesCloseTheShape() {
        let points = (0..<8).map { CGPoint(x: cos(Double($0) * .pi / 4), y: sin(Double($0) * .pi / 4)) }, curves = Blob.curves(points)
        XCTAssertEqual(curves.count, 8)
        XCTAssertEqual(curves.last?.2, points.first)
        for (a, b, p) in curves { for point in [a, b, p] { XCTAssertEqual((point.x * point.x + point.y * point.y).squareRoot(), 1, accuracy: 0.05) } }
        XCTAssertTrue(Blob.curves([]).isEmpty)
    }

    func testBrokenRangesFallBack() {
        XCTAssertEqual(Blob.ranges(.null), [0.0...0, 0.7...0.8, 0.8...0.9])
        XCTAssertEqual(Blob.ranges(.list([.list([.double(0.9), .double(0.2)]), .null, .list([.double(-3)])])), [0.2...0.9, 0.7...0.8, 0.0...0])
    }
}
