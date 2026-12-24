import Foundation
import XCTest
@testable import LoomDesktop

final class ReelTests: XCTestCase {
    private func moment(_ reel: inout Reel, _ name: String, _ time: Double, _ turn: Int, lasting length: Double = 2) -> Double? {
        reel.moment(name, lasting: length, at: time, turn: turn)
    }

    func testAPageAnimationLoopsFromItsFirstFrame() throws {
        var reel = Reel()
        for turn in 0..<400 {
            let time = 7 + Double(turn) / 60, now = try XCTUnwrap(moment(&reel, "lottie:duck", time, turn))
            XCTAssertEqual(now, (time - 7).truncatingRemainder(dividingBy: 2), accuracy: 1e-9)
        }
    }

    func testAnimationStartsAgainAfterItLeftTheScreen() {
        var reel = Reel()
        XCTAssertEqual(moment(&reel, "lottie:duck", 1, 1), 0)
        XCTAssertEqual(moment(&reel, "lottie:duck", 1.5, 2), 0.5)
        XCTAssertEqual(moment(&reel, "lottie:duck", 1.7, 4), 0)
    }

    func testOncePlaysToTheEndAndStaysThere() throws {
        var reel = Reel()
        XCTAssertEqual(moment(&reel, "lottie:duck:once", 0, 0), 0)
        XCTAssertEqual(moment(&reel, "lottie:duck:once", 1, 1), 1)
        for turn in 2..<9 { XCTAssertEqual(try XCTUnwrap(moment(&reel, "lottie:duck:once", Double(turn * 3), turn)), 1.998, accuracy: 1e-9) }
    }

    func testStillAndEmptyAnimationsDoNotMove() {
        var reel = Reel()
        XCTAssertNil(moment(&reel, "lottie:duck:still", 5, 1))
        XCTAssertNil(moment(&reel, "lottie:duck", 5, 1, lasting: 0))
        XCTAssertNil(moment(&reel, "lottie:menu_copy", 5, 1))
    }

    func testAMenuIconPlaysOnceWhileThePointerIsOverIt() {
        var reel = Reel()
        XCTAssertEqual(moment(&reel, "lottie:menu_copy:hot", 1, 1), 0)
        XCTAssertEqual(moment(&reel, "lottie:menu_copy:hot", 2.5, 2), 1.5)
        XCTAssertNil(moment(&reel, "lottie:menu_copy:hot", 3.5, 3))
        XCTAssertEqual(moment(&reel, "lottie:menu_edit:hot", 3.6, 4), 0)
        XCTAssertEqual(moment(&reel, "lottie:menu_copy:hot", 3.7, 5), 0)
    }

    func testATabIconMovesOnlyWhenAsked() {
        var reel = Reel()
        XCTAssertNil(moment(&reel, "tab.lottie:chats", 1, 1))
        reel.play("tab.lottie:chats", at: 1)
        XCTAssertEqual(moment(&reel, "tab.lottie:chats", 2, 2), 1)
        XCTAssertNil(moment(&reel, "tab.lottie:chats", 3, 3))
        XCTAssertEqual(moment(&reel, "wave", 3, 4), 3)
    }

    func testManyNamesDoNotPileUp() {
        var reel = Reel()
        for turn in 0..<5000 { _ = moment(&reel, "lottie:sticker\(turn)", Double(turn), turn) }
        XCTAssertLessThanOrEqual(reel.kept, Reel.most)
    }

    func testEveryAnimationOnABusyPageKeepsItsPace() throws {
        var reel = Reel()
        for turn in 0..<50 {
            for index in 0..<200 { XCTAssertEqual(try XCTUnwrap(moment(&reel, "lottie:sticker\(index)", Double(turn) / 100, turn)), Double(turn) / 100, accuracy: 1e-9) }
        }
        XCTAssertEqual(reel.kept, 200)
    }
}
