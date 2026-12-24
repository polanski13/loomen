@testable import LoomDesktop
import XCTest

final class MemoTests: XCTestCase {
    func testARememberedAnswerIsTheSameAndTheMemoryHasALimit() {
        var made = 0, dice = SystemRandomNumberGenerator()
        for most in [1, 2, 7, 64] {
            var memo = Memo<Int>(most) { made += 1; return $0.utf8.reduce(17) { $0 &* 31 &+ Int($1) } }
            for _ in 0..<2000 {
                let name = "name \(Int.random(in: 0..<most * 3, using: &dice))"
                XCTAssertEqual(memo(name), name.utf8.reduce(17) { $0 &* 31 &+ Int($1) })
                XCTAssertLessThanOrEqual(memo.count, most)
            }
            made = 0
            for _ in 0..<50 { _ = memo("one") }
            XCTAssertLessThanOrEqual(made, 1)
        }
    }

    func testThePersonBehindAnAvatar() {
        for (name, initials, letters) in [
            ("avatar:Mira Lindqvist", "ML", nil), ("peer:ada", "A", nil), ("peer:Ada Vega:like:Ada Park:letters:13", "AV", 13), ("avatar:Loom Web Team", "LW", nil),
            ("avatar:  ", "", nil), ("avatar:", "", nil), ("photo:sample", "", nil), ("avatar:\u{1F98A} fox", "\u{1F98A}F", nil), ("avatar:ёлка", "Ё", nil),
        ] as [(String, String, Double?)] {
            let person = Person(name)
            XCTAssertEqual(person.initials, initials, name)
            XCTAssertEqual(person.letters, letters, name)
            XCTAssertEqual(person.tone, Painter.tone(name), name)
        }
    }
}
