import XCTest
@testable import LoomDesktop

final class WordsFileTests: XCTestCase {
    private func read(_ text: String) throws -> [String: String] { try Environment.parse([UInt8](text.utf8)) }

    func testReadsWordsWithEveryEscape() throws {
        let words = try read("/* note */\n\"A.One\" = \"one\";\n\n\"B\"=\"two \\\"quoted\\\"\\nnext \\\\ \\t %1$@\" ;\n  \n\"Юг\" = \"\";\nplain line\n\"C\" = \"last\";")
        XCTAssertEqual(words, ["A.One": "one", "B": "two \"quoted\"\nnext \\ \\t %1$@", "Юг": "", "C": "last"])
    }

    func testRefusesBrokenLines() {
        for text in ["\"A\" \"b\";", "\"A\" = \"b\"", "\"A\" = \"b;\n", "\"A", "\"", "\"A\" = b;", "\"A\" = \"b\\"] { XCTAssertThrowsError(try read(text), text) }
        XCTAssertThrowsError(try read("\"A\" = \"b\";\n\n\"C\" = ;")) { XCTAssertTrue("\($0)".contains("3"), "\($0)") }
    }

    func testReadsBackAnyWords() throws {
        var random = SplitMix(seed: 7)
        let letters = ["a", "\"", "\\", "\n", ";", "=", " ", "ю", "👍", "%", "n", "\t"]
        for _ in 0..<400 {
            let words = Dictionary((0..<8).map { _ in (random.pick(letters), random.pick(letters)) }, uniquingKeysWith: { $1 })
            func safe(_ text: String) -> String { text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n") }
            XCTAssertEqual(try read(words.map { "\"\(safe($0))\" = \"\(safe($1))\";" }.joined(separator: "\n")), words)
        }
    }

    func testNeverCrashesOnNoise() {
        var random = SplitMix(seed: 11)
        for _ in 0..<4000 { _ = try? read(random.pick(["\"", "\\", "=", ";", "\n", " ", "a", "n"])) }
    }
}

private struct SplitMix {
    var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }

    mutating func pick(_ letters: [String]) -> String { (0...Int(next() % 12)).map { _ in letters[Int(next() % UInt64(letters.count))] }.joined() }
}
