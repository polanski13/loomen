import Foundation
import XCTest
import LoomCore
#if canImport(Dispatch)
import Dispatch
#endif

final class DispatchContractTests: XCTestCase {
    private struct Generator {
        var state: UInt64

        mutating func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
    }

    private final class Trace {
        var entries: [Int] = []
    }

    private func pump(_ seconds: Double) { runMainLoop(until: Date().addingTimeInterval(seconds)) }

    private func pump(until done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(5)
        while !done(), Date() < end { pump(0.001) }
        XCTAssertTrue(done(), "not finished in five seconds", file: file, line: line)
    }

    private func stall(_ seconds: Double) {
        let end = DispatchTime.now() + seconds
        while DispatchTime.now() < end {}
    }

    func testNestedWorkRunsBreadthFirst() {
        for seed in 0..<40 as Range<UInt64> {
            var generator = Generator(state: seed)
            var children: [[Int]] = [[]]
            for id in 1..<60 {
                children.append([])
                children[generator.next(id)].append(id)
            }
            var expected = [0]
            var cursor = 0
            while cursor < expected.count {
                expected += children[expected[cursor]]
                cursor += 1
            }
            let trace = Trace()
            func enqueue(_ id: Int) {
                DispatchQueue.main.async {
                    trace.entries.append(id)
                    children[id].forEach(enqueue)
                }
            }
            enqueue(0)
            XCTAssertEqual(trace.entries, [])
            pump { trace.entries.count == expected.count }
            XCTAssertEqual(trace.entries, expected, "seed \(seed)")
        }
    }

    func testDelayedWorkFollowsDeadlinesAndSkipsCancelledItems() {
        var generator = Generator(state: 7)
        for round in 0..<6 {
            let count = 10
            var slots = Array(0..<count)
            for index in slots.indices { slots.swapAt(index, generator.next(count)) }
            let start = DispatchTime.now()
            let trace = Trace()
            var cancelled: Set<Int> = []
            for slot in slots {
                let deadline = start + 0.02 + Double(slot) * 0.006
                let item = DispatchWorkItem {
                    XCTAssertFalse(DispatchTime.now() < deadline)
                    trace.entries.append(slot)
                }
                DispatchQueue.main.asyncAfter(deadline: deadline, execute: item)
                if slot > 0, slot < count - 1, generator.next(3) == 0 {
                    cancelled.insert(slot)
                    item.cancel()
                }
            }
            let expected = (0..<count).filter { !cancelled.contains($0) }
            pump { trace.entries.last == count - 1 }
            XCTAssertEqual(trace.entries, expected, "round \(round)")
        }
    }

    func testWorkCanCancelALaterItem() {
        let trace = Trace()
        let later = DispatchWorkItem { trace.entries.append(2) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: later)
        DispatchQueue.main.async {
            trace.entries.append(1)
            later.cancel()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { trace.entries.append(3) }
        pump { trace.entries.last == 3 }
        XCTAssertEqual(trace.entries, [1, 3])
        XCTAssertTrue(later.isCancelled)
    }

    func testBackgroundWorkKeepsItsOrderAndReturnsToMain() {
        let queue = DispatchQueue(label: "loom.tests.contract", qos: .utility)
        let trace = Trace()
        for id in 0..<50 {
            queue.async { DispatchQueue.main.async { trace.entries.append(id) } }
        }
        XCTAssertEqual(trace.entries, [])
        pump { trace.entries.count == 50 }
        XCTAssertEqual(trace.entries, Array(0..<50))
    }

    func testRepeatingTimerStopsWhenItsHandlerCancelsIt() {
        let trace = Trace()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.005, repeating: 0.005)
        timer.setEventHandler {
            trace.entries.append(trace.entries.count)
            if trace.entries.count == 4 { timer.cancel() }
        }
        timer.resume()
        pump { trace.entries.count == 4 }
        pump(0.03)
        XCTAssertEqual(trace.entries, [0, 1, 2, 3])
    }

    func testSingleShotTimerFiresOnceAndCanBeMoved() {
        let trace = Trace()
        let start = DispatchTime.now()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler {
            XCTAssertFalse(DispatchTime.now() < start + 0.03)
            trace.entries.append(1)
        }
        timer.schedule(deadline: start + 0.005)
        timer.resume()
        timer.schedule(deadline: start + 0.03)
        pump { !trace.entries.isEmpty }
        pump(0.03)
        XCTAssertEqual(trace.entries, [1])
        timer.cancel()
    }

    func testMissedTicksMergeAndKeepThePhase() {
        func round() -> [Double] {
            let start = DispatchTime.now()
            var offsets: [Double] = []
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: start + 0.04, repeating: 0.04, leeway: .nanoseconds(0))
            timer.setEventHandler { offsets.append(Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000) }
            timer.resume()
            stall(0.18)
            pump { offsets.count == 2 }
            timer.cancel()
            return offsets
        }
        let quiet = (0..<8).lazy.map { _ in round() }.first { $0.count == 2 && abs($0[0] - 0.18) < 0.015 && abs($0[1] - 0.2) < 0.015 }
        XCTAssertNotNil(quiet)
    }

    func testDroppedTimerNeverFires() {
        let trace = Trace()
        func start() {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 0.005, repeating: 0.005)
            timer.setEventHandler { trace.entries.append(1) }
            timer.resume()
        }
        start()
        pump(0.04)
        XCTAssertEqual(trace.entries, [])
    }

    #if !canImport(Dispatch)
    func testDrainReportsWhenToWakeAndNeverStarvesTheFrame() throws {
        XCTAssertNil(DispatchQueue.main.drain())
        let trace = Trace()
        func again() {
            trace.entries.append(1)
            DispatchQueue.main.async(execute: again)
        }
        DispatchQueue.main.async(execute: again)
        XCTAssertEqual(DispatchQueue.main.drain(), 0)
        XCTAssertEqual(trace.entries.count, 1)
        XCTAssertEqual(DispatchQueue.main.drain(), 0)
        XCTAssertEqual(trace.entries.count, 2)
    }
    #endif
}
