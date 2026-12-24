import Foundation
import LoomCore
import XCTest

let placementAccuracy: CGFloat = max(1e-9, 6400 * .ulpOfOne)
let hasExactWideIntegers = Int.bitWidth == 64

func wide(_ number: Int64) -> Value { LoomWholeNumbers.value(number) }

func assertFrames(_ actual: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
    guard CGFloat.ulpOfOne > 1e-12 else { return XCTAssertEqual(actual, expected, file: file, line: line) }
    let numbers = [actual, expected].map { $0.split(whereSeparator: { ",;".contains($0) }).compactMap { Double($0) } }
    XCTAssertEqual(numbers[0].count, numbers[1].count, file: file, line: line)
    for (a, b) in zip(numbers[0], numbers[1]) { XCTAssertEqual(a, b, accuracy: 0.001, file: file, line: line) }
}

func runMainLoop(until end: Date) {
    #if canImport(Dispatch)
    RunLoop.main.run(until: end)
    #else
    repeat { DispatchQueue.main.drain() } while Date() < end
    #endif
}

#if os(WASI)
final class Expectation {
    let description: String
    private(set) var isFulfilled = false

    init(_ description: String) { self.description = description }

    func fulfill() { isFulfilled = true }
}

extension XCTestCase {
    func expectation(description: String) -> Expectation { Expectation(description) }

    func wait(for expectations: [Expectation], timeout: Double, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while expectations.contains(where: { !$0.isFulfilled }), Date() < end { runMainLoop(until: Date()) }
        for missed in expectations where !missed.isFulfilled { XCTFail("not fulfilled: \(missed.description)", file: file, line: line) }
    }
}
#endif
