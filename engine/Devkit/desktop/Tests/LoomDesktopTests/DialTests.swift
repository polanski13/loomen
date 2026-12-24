@testable import LoomDesktop
import XCTest

final class DialTests: XCTestCase {
    private func show(_ dial: inout Dial, _ figure: Dial.Figure, _ progress: Double = 0, at time: Double, animated: Bool = true) {
        dial.show(figure, progress: progress, force: false, twist: true, clockwise: true, animated: animated, at: time)
    }

    func testEveryNameOfAStateIsKnown() {
        let names: [(String, Dial.Figure)] = [("remote", .remote), ("download", .remote), ("fetching", .fetching), ("loading", .fetching), ("cancel", .fetching), ("impossible", .impossible),
                                              ("play", .play), ("done", .success), ("icon", .icon("star")), ("none", .none), ("", .none)]
        for (name, figure) in names { XCTAssertEqual(Dial.Figure(name, icon: "star"), figure) }
        XCTAssertEqual(Dial.Figure("icon", icon: ""), .none)
    }

    func testTheFirstStateAppearsAtOnce() {
        var dial = Dial()
        show(&dial, .play, at: 5)
        XCTAssertEqual(dial.parts(at: 5), [Dial.Part(figure: .play)])
        XCTAssertNil(dial.arc(at: 5))
        XCTAssertFalse(dial.live)
    }

    func testOneFigureGivesWayToAnother() {
        var dial = Dial()
        show(&dial, .play, at: 0)
        show(&dial, .icon("pause"), at: 1)
        let start = dial.parts(at: 1)
        XCTAssertEqual(start.map(\.figure), [.play, .icon("pause")])
        XCTAssertEqual(start.map(\.alpha), [1, 0])
        let middle = dial.parts(at: 1.1)
        XCTAssertEqual(middle[0].alpha + middle[1].alpha, 1, accuracy: 1e-9)
        XCTAssertTrue(middle[0].scale > 0.6 && middle[0].scale < 1 && middle[1].scale > 0.6 && middle[1].scale < 1)
        show(&dial, .icon("pause"), at: 1.3)
        XCTAssertEqual(dial.parts(at: 1.3), [Dial.Part(figure: .icon("pause"))])
        XCTAssertFalse(dial.live)
    }

    func testTheArrowBendsIntoACrossAndBack() {
        var dial = Dial()
        show(&dial, .remote, at: 0)
        show(&dial, .fetching, 0.3, at: 1)
        show(&dial, .fetching, 0.3, at: 1.1)
        let bend = dial.parts(at: 1.1)
        XCTAssertEqual(bend.count, 1)
        XCTAssertTrue(bend[0].bend! > 0 && bend[0].bend! < 1)
        show(&dial, .fetching, 0.3, at: 2)
        XCTAssertEqual(dial.parts(at: 2), [Dial.Part(figure: .fetching)])
        let arc = dial.arc(at: 2)!
        XCTAssertEqual(arc.alpha, 1)
        XCTAssertEqual(arc.share, 0.3, accuracy: 1e-9)
        XCTAssertEqual(arc.turn, .pi, accuracy: 1e-9)
        XCTAssertTrue(dial.live)
        show(&dial, .play, at: 3)
        show(&dial, .play, at: 4)
        XCTAssertNil(dial.arc(at: 4))
        XCTAssertFalse(dial.live, "nothing is redrawn once the ring has gone")
    }

    func testRandomChangesAlwaysComeToRest() {
        var seed: UInt64 = 3
        func next(_ limit: UInt64) -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) % limit)
        }
        let figures: [Dial.Figure] = [.none, .remote, .fetching, .impossible, .play, .success, .icon("a")]
        for _ in 0..<300 {
            var dial = Dial(), time = 0.0
            for _ in 0..<20 {
                time += next(40) / 100
                show(&dial, figures[Int(next(7))], next(101) / 100, at: time, animated: next(4) > 0)
                for part in dial.parts(at: time) { XCTAssertTrue(part.alpha >= 0 && part.alpha <= 1 && part.scale >= 0.6 && part.scale <= 1) }
                if let arc = dial.arc(at: time) { XCTAssertTrue(arc.alpha <= 1 && arc.share >= 0 && arc.share <= 1.0001) }
            }
            show(&dial, .play, at: time + 1)
            show(&dial, .play, at: time + 3)
            XCTAssertFalse(dial.live)
            XCTAssertEqual(dial.parts(at: time + 3), [Dial.Part(figure: .play)])
        }
    }
}
