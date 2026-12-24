@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class CroppedTests: XCTestCase {
    private func ink(_ body: String) throws -> CGRect {
        try LoomSVG.compile("<svg viewBox=\"0 0 100 100\">\(body)</svg>").vector.content.ink
    }

    private func same(_ a: CGRect, _ b: CGRect, line: UInt = #line) {
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.width, b.width), (a.height, b.height)] { XCTAssertEqual(x, y, accuracy: 0.01, line: line) }
    }

    func testTheInkCoversShapesGroupsAndStrokes() throws {
        same(try ink("<rect x=\"10\" y=\"20\" width=\"30\" height=\"40\"/>"), CGRect(x: 10, y: 20, width: 30, height: 40))
        same(try ink("<circle cx=\"30\" cy=\"84\" r=\"43\"/>"), CGRect(x: -13, y: 41, width: 86, height: 86))
        same(try ink("<g transform=\"translate(50 0) scale(2)\"><rect x=\"5\" y=\"5\" width=\"10\" height=\"10\"/></g><rect width=\"1\" height=\"1\"/>"), CGRect(x: 0, y: 0, width: 80, height: 30))
        same(try ink("<rect x=\"10\" y=\"10\" width=\"20\" height=\"20\" fill=\"none\" stroke=\"#000\" stroke-width=\"4\"/>"), CGRect(x: 8, y: 8, width: 24, height: 24))
        XCTAssertTrue(try ink("").isNull)
    }

    func testOnlyADrawingThatLeavesItsFrameIsCropped() {
        let frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        XCTAssertEqual(Crop(frame, frame, frame, Radii()), .none)
        XCTAssertEqual(Crop(CGRect(x: 0, y: 0, width: 41, height: 40), frame, frame, Radii()), .straight)
        XCTAssertEqual(Crop(frame, frame, frame, Radii(10)), .round)
        XCTAssertEqual(Crop(frame.insetBy(dx: 4, dy: 4), frame, frame, Radii(10)), .none)
        XCTAssertEqual(Crop(frame.insetBy(dx: 4, dy: 4), frame, frame, Radii(20)), .round)
        XCTAssertEqual(Crop(CGRect(x: 5, y: 5, width: 30, height: 60), frame, frame, Radii(10)), .round)
    }

    func testNothingRoundedIsLeftUncroppedInRandomFrames() {
        var state: UInt64 = 9
        func random(_ most: Double) -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(UInt64(1) << 31) * most
        }
        for round in 0..<4000 {
            let side = 10 + random(90), r = random(side / 2), frame = CGRect(x: 0, y: 0, width: side, height: side)
            let ink = CGRect(x: random(side / 2), y: random(side / 2), width: random(side), height: random(side))
            guard Crop(ink, frame, frame, Radii(r)) != .round, r > 0 else { continue }
            for x in [ink.minX, ink.maxX] {
                for y in [ink.minY, ink.maxY] {
                    let dx = max(r - Double(x), Double(x) - (side - r), 0), dy = max(r - Double(y), Double(y) - (side - r), 0)
                    XCTAssertLessThanOrEqual((dx * dx + dy * dy).squareRoot(), r + 0.001, "round \(round)")
                }
            }
        }
    }
}
