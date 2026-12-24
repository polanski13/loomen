import LoomCompiler
import LoomCore
import XCTest

final class NestedLoopScopeTests: XCTestCase {
    func testABranchAfterALoopOfComponentsWithTheirOwnNamesFollowsTheState() throws {
        let screen = LoomRuntime(document: try LoomCompiler.compile("""
        state items = []
        component Row(item) {
            let title = item
            Text(title).frame(width: 10, height: 10)
        }
        VStack(spacing: 0) {
            let gaps = filter(range(count(items)), j => items[j] == 0)
            let starts = [0] + map(gaps, s => s + 1)
            let ends = gaps + [count(items)]
            for b in range(0, count(starts)) key b {
                for i in range(starts[b], ends[b]) key i { Row(item: items[i]) }
                if b < count(gaps) { Rect().frame(width: 10, height: 1) }
            }
        }
        """))
        let engine = LayoutEngine(measurer: FixedMeasurer())
        var seed: UInt32 = 7
        for _ in 0..<500 {
            let items = (0..<12).map { _ in
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return Int(seed >> 24) % 3
            }.prefix(Int(seed >> 16) % 13)
            screen.set("items", .list(items.map(Value.int)))
            _ = screen.flush()
            XCTAssertEqual(engine.size(screen.root, CGSize(width: 100, height: CGFloat.infinity)).height, CGFloat(items.reduce(0) { $0 + ($1 == 0 ? 1 : 10) }), "\(items)")
        }
    }
}
