import Foundation
import XCTest
@testable import LoomCompiler
@testable import LoomCore

final class WholeNumbersTests: XCTestCase {
    private struct Generator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ state >> 29
        }

        mutating func signed(bits: Int) -> Int64 {
            let magnitude = Int64(next() >> UInt64(64 - bits))
            return next() & 1 == 0 ? magnitude : -magnitude
        }
    }

    private static let edges: [Int64] = [31, 32, 40, 52].flatMap { shift in
        [-1, 0, 1].flatMap { offset in [1 << Int64(shift) + offset, -(1 << Int64(shift)) + offset] }
    }

    private func samples(_ seed: UInt64, count: Int = 2000) -> [Int64] {
        var generator = Generator(state: seed)
        return Self.edges + (0..<count).map { index in generator.signed(bits: 1 + index % 52) }
    }

    private func assertNumber(_ value: Value?, _ number: Int64, _ note: String = "", line: UInt = #line) {
        if hasExactWideIntegers { return XCTAssertEqual(value, .int(Int(number)), note, line: line) }
        XCTAssertEqual(value?.asDouble, Double(number), note, line: line)
    }

    private func run(_ expression: String, _ inputs: [Value]) throws -> [Value] {
        let document = try LoomCompiler.compile("state out = []\non run(items) { out = map(items, v => \(expression)) }\nText(\"\")")
        return try stride(from: 0, to: inputs.count, by: 250).flatMap { start -> [Value] in
            let runtime = LoomRuntime(document: document)
            XCTAssertTrue(runtime.handle("run", [.list(Array(inputs[start..<min(inputs.count, start + 250)]))]))
            return try XCTUnwrap(runtime.value(of: "out")?.asList)
        }
    }

    func testArithmeticIsExactUpToTheDoubleRange() throws {
        let left = samples(1), right = Array(samples(2).reversed())
        let pairs = zip(left, right).map { a, b in (a / 2, b / 2) }
        let output = try run("[v[0] + v[1], v[0] - v[1], v[0] == v[1], v[0] < v[1]]", pairs.map { .list([wide($0), wide($1)]) })
        for ((a, b), result) in zip(pairs, output) {
            let items = try XCTUnwrap(result.asList)
            assertNumber(items[0], a + b, "\(a) + \(b)")
            assertNumber(items[1], a - b, "\(a) - \(b)")
            XCTAssertEqual(Array(items[2...]), [.bool(a == b), .bool(a < b)], "\(a) \(b)")
        }
    }

    func testTextAndParsingKeepEveryDigit() throws {
        let numbers = samples(3)
        let output = try run("[\"\\(v)\", parseInt(\"\\(v)\"), \"\\(v + 0)\", jsonEncode([v])]", numbers.map(wide))
        for (number, result) in zip(numbers, output) {
            let items = try XCTUnwrap(result.asList)
            XCTAssertEqual(items[0], .string(String(number)))
            assertNumber(items[1], number)
            XCTAssertEqual(items[2], .string(String(number)))
            XCTAssertEqual(items[3], .string("[\(number)]"))
        }
    }

    func testBuiltinsAcceptNumbersBeyondThirtyTwoBits() throws {
        let sizes = [2_147_483_647, 2_147_483_648, 5_000_000_000, 7_000_000_000_000] as [Int64]
        let output = try run("[formatFileSize(v), l10nPlural(\"files\", v)]", sizes.map(wide))
        for (size, result) in zip(sizes, output) {
            let items = try XCTUnwrap(result.asList)
            let digits = items[0].text.prefix { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".")
            let unit = pow(1000, (log10(Double(size)) / 3).rounded(.down))
            XCTAssertEqual(try XCTUnwrap(Double(digits)), Double(size) / unit, accuracy: 0.06, "\(size) \(items[0].text)")
            XCTAssertNotEqual(items[1], .null, "\(size)")
        }
    }

    func testLiteralsSurviveTheCompiledDocument() throws {
        let numbers = Self.edges
        let source = "state out = [\(numbers.map(String.init).joined(separator: ", "))]\nText(\"\")"
        let document = try LoomCompiler.compile(source)
        let decoded = try Document(data: document.encoded())
        for candidate in [document, decoded] {
            let output = try XCTUnwrap(LoomRuntime(document: candidate).value(of: "out")?.asList)
            XCTAssertEqual(output.count, numbers.count)
            for (value, number) in zip(output, numbers) { assertNumber(value, number) }
        }
    }

    func testCompactRowsKeepHeightAndKey() throws {
        var generator = Generator(state: 4)
        for _ in 0..<2000 {
            let height = Int(generator.next() % 2_097_151) + 1
            let key = Int(generator.next() % 2_147_483_647) + 1
            let row = LoomTableRow.compact(height: CGFloat(height), key: key, revision: 1)
            XCTAssertEqual(LoomTableRow.height(row), CGFloat(height))
            XCTAssertEqual(LoomTableRow.identity(row)?.key, key)
        }
    }

    func testRandomStaysInsideItsRange() throws {
        let output = try run("random(v)", (0..<500).map { .int($0) }).compactMap(\.asDouble)
        XCTAssertEqual(output.count, 500)
        XCTAssertTrue(output.allSatisfy { (0..<1).contains($0) })
        XCTAssertGreaterThan(Set(output).count, 490)
        XCTAssertEqual(output.reduce(0, +) / 500, 0.5, accuracy: 0.06)
    }

    func testHexKeepsEveryDigit() throws {
        let numbers = samples(6)
        let output = try run("hex(v)", numbers.map(wide))
        for (number, result) in zip(numbers, output) { XCTAssertEqual(result, .string(String(number, radix: 16)), "\(number)") }
    }

    func testRandomDependsOnTheWholeSeed() throws {
        let seeds = samples(5, count: 300)
        let output = try run("random(v)", seeds.map(wide))
        for (seed, result) in zip(seeds, output) {
            var mixed = UInt64(bitPattern: seed) &+ 0x9E37_79B9_7F4A_7C15
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            mixed ^= mixed >> 31
            XCTAssertEqual(result, .double(Double(mixed >> 11) * 0x1p-53), "\(seed)")
        }
    }
}
