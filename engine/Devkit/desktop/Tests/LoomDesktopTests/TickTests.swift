@testable import LoomDesktop
import LoomCore
import XCTest

final class TickTests: XCTestCase {
    func testTheFirstLookIsNotAnimated() {
        for on in [true, false] {
            var tick = Tick()
            tick.show(on, at: 3, animated: true)
            XCTAssertFalse(tick.live(at: 3))
            XCTAssertEqual(tick.look(at: 3).opacity, on ? 1 : 0)
            XCTAssertEqual(tick.look(at: 3).scale, on ? 1 : Tick.small)
        }
    }

    func testAChangeMovesLikeOnTheMac() {
        var tick = Tick()
        tick.show(false, at: 0, animated: true)
        tick.show(true, at: 1, animated: true)
        XCTAssertEqual(tick.look(at: 1).opacity, 0, accuracy: 1e-9)
        XCTAssertEqual(tick.look(at: 1).scale, Tick.small, accuracy: 1e-9)
        XCTAssertTrue(tick.live(at: 1.25))
        XCTAssertEqual(tick.look(at: 1.2).opacity, 1, accuracy: 1e-6)
        XCTAssertFalse(tick.live(at: 1.31))
        XCTAssertEqual(tick.look(at: 1.31).scale, 1, accuracy: 1e-6)
    }

    func testRandomTapsNeverJumpAndAlwaysSettle() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<400 {
            var tick = Tick(), time = 0.0, on = Bool.random(using: &random)
            tick.show(on, at: time, animated: true)
            for _ in 0..<8 {
                time += Double.random(in: 0...0.4, using: &random)
                let before = tick.look(at: time)
                on = Bool.random(using: &random)
                tick.show(on, at: time, animated: true)
                XCTAssertEqual(tick.look(at: time).opacity, before.opacity, accuracy: 1e-9)
                XCTAssertEqual(tick.look(at: time).scale, before.scale, accuracy: 1e-9)
                let look = tick.look(at: time + Double.random(in: 0...0.4, using: &random))
                XCTAssertTrue((0...1).contains(look.opacity) && look.scale >= 0 && look.scale < 1.2)
            }
            XCTAssertFalse(tick.live(at: time + 0.31))
            XCTAssertEqual(tick.look(at: time + 0.31).opacity, on ? 1 : 0, accuracy: 1e-9)
            XCTAssertEqual(tick.look(at: time + 0.31).scale, on ? 1 : Tick.small, accuracy: 1e-6)
        }
    }

    func testAChangeWithoutMotionLandsAtOnce() {
        var tick = Tick()
        tick.show(false, at: 0, animated: true)
        tick.show(true, at: 1, animated: false)
        XCTAssertFalse(tick.live(at: 1))
        XCTAssertEqual(tick.look(at: 1).opacity, 1)
    }
}
