import XCTest
@testable import LoomDesktop

final class CarveTests: XCTestCase {
    private struct Dice {
        var state: UInt64

        mutating func roll(_ low: Double, _ high: Double) -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return low + (high - low) * Double(state >> 33) / Double(1 << 31)
        }
    }

    private func depth(_ p: CGPoint, _ rect: CGRect, _ radii: Radii) -> Double {
        let radii = radii.clamped(rect.size), left = Double(p.x - rect.midX) < 0, top = Double(p.y - rect.midY) < 0
        let r = top ? (left ? radii.tl : radii.tr) : (left ? radii.bl : radii.br)
        let x = Double(abs(p.x - rect.midX) - rect.width / 2) + r, y = Double(abs(p.y - rect.midY) - rect.height / 2) + r
        return min(max(x, y), 0) + (max(x, 0) * max(x, 0) + max(y, 0) * max(y, 0)).squareRoot() - r
    }

    private func holds(_ p: CGPoint, _ points: [CGPoint]) -> Bool {
        var inside = false
        for (i, a) in points.enumerated() {
            let b = points[(i + points.count - 1) % points.count]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
        }
        return inside
    }

    func testShapesMeetTheRoundedClipExactly() {
        var dice = Dice(state: 24), kinds = [0, 0, 0], checked = 0
        for round in 0..<20_000 {
            let clip = CGRect(x: 0, y: 0, width: dice.roll(20, 300), height: dice.roll(20, 300)), rounds = Radii([0, 1, 2, 3].map { _ in dice.roll(0, 1) < 0.2 ? 0 : dice.roll(1, 60) }).clamped(clip.size)
            var area = CGRect(x: dice.roll(-80, 200), y: dice.roll(-80, 200), width: dice.roll(4, 320), height: dice.roll(4, 320))
            if round % 4 == 0 { area.origin.x = 0 }
            if round % 6 == 0 { area.origin.y = 0 }
            if round % 8 == 0 { area.size.width = clip.width }
            let radii = round % 5 == 0 ? Radii() : Radii(dice.roll(0, 1) < 0.3 ? 400 : dice.roll(0, 50)).clamped(area.size)
            let shape = Carve.shape(area, radii, in: clip, rounds)
            switch shape {
            case let .box(rect, _): kinds[rect == area ? 0 : 1] += 1
            case .path: kinds[2] += 1
            }
            for _ in 0..<40 {
                let p = CGPoint(x: dice.roll(-5, Double(clip.width) + 5), y: dice.roll(-5, Double(clip.height) + 5))
                let far = max(depth(p, area, radii), depth(p, clip, rounds))
                guard abs(far) > 0.75, clip.contains(p) else { continue }
                checked += 1
                let drawn: Bool
                switch shape {
                case let .box(rect, radii): drawn = rect.width > 0 && depth(p, rect, radii) < 0
                case let .path(points): drawn = holds(p, points)
                }
                XCTAssertEqual(drawn, far < 0, "round \(round): \(area) \(radii.corners) in \(clip) \(rounds.corners) at \(p)")
                if drawn != (far < 0) { return }
            }
        }
        XCTAssertGreaterThan(checked, 400_000)
        XCTAssertGreaterThan(kinds.min() ?? 0, 500, "\(kinds)")
    }

    func testCircleOverTheCornerStaysRound() throws {
        guard case let .path(points) = Carve.shape(CGRect(x: -36, y: 115, width: 240, height: 240), Radii(120), in: CGRect(x: 0, y: 0, width: 280, height: 280), Radii(24)) else { return XCTFail("a box") }
        for p in points where p.x > 30 && p.y < 270 { XCTAssertEqual(hypot(Double(p.x) - 84, Double(p.y) - 235), 120, accuracy: 0.05) }
        XCTAssertFalse(holds(CGPoint(x: 3, y: 277), points))
        XCTAssertTrue(holds(CGPoint(x: 150, y: 278), points))
    }

    func testRowCutByTheEdgeKeepsItsShape() {
        let row = CGRect(x: 40, y: -20, width: 100, height: 44), clip = CGRect(x: 0, y: 0, width: 200, height: 200)
        guard case let .box(rect, radii) = Carve.shape(row, Radii(10), in: clip, Radii(16)) else { return XCTFail("a path") }
        XCTAssertEqual(rect, row)
        XCTAssertEqual(radii, Radii(10))
    }

    func testRowsOfACardTakeItsCorners() {
        let clip = CGRect(x: 10, y: 10, width: 200, height: 300)
        guard case let .box(rect, radii) = Carve.shape(CGRect(x: 10, y: 10, width: 200, height: 44), Radii(), in: clip, Radii(16)) else { return XCTFail("a path") }
        XCTAssertEqual(rect, CGRect(x: 10, y: 10, width: 200, height: 44))
        XCTAssertEqual(radii.corners, [16, 16, 0, 0])
    }

    func testRingIsThinnerInside() {
        let (rect, radii) = Carve.ring(CGRect(x: 0, y: 0, width: 40, height: 20), Radii(400), 2)
        XCTAssertEqual(rect, CGRect(x: 2, y: 2, width: 36, height: 16))
        XCTAssertEqual(radii.corners, [8, 8, 8, 8])
    }
}
