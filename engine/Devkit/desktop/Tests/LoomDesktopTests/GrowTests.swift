import Foundation
@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class GrowTests: XCTestCase {
    private let size = CGSize(width: 300, height: 200)

    private func box(_ anchor: String, _ track: String, _ values: [Int], at time: Double) throws -> Shown {
        let source = "ZStack { Rect().frame(width: 40, height: 20).anchor(\"\(anchor)\").keyframes(\(track): \(values), duration: 1, curve: \"linear\").id(\"box\") }"
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        screen.frame(size, scale: 1, time: time)
        let root = screen.session.layout(in: size)
        return try XCTUnwrap(root.first { $0.style.id == "box" }?.renderObject as? Shown)
    }

    func testAnAnimatedWidthGrowsAroundItsAnchor() throws {
        for (anchor, part) in [("leading", 0.0), ("center", 0.5), ("trailing", 1.0), ("topLeading", 0.0), ("bottomTrailing", 1.0)] {
            for (time, width) in [(0.25, 25.0), (0.5, 50.0), (0.75, 75.0)] {
                let shown = try box(anchor, "width", [0, 100], at: time), look = shown.now.frame, model = shown.look.frame
                XCTAssertEqual(look.z, width, accuracy: 0.01, anchor)
                XCTAssertEqual(look.x + look.z * part, model.x + model.z * part, accuracy: 1e-6, anchor)
                XCTAssertEqual(look.y, model.y, anchor)
                XCTAssertEqual(look.w, model.w, anchor)
            }
        }
    }

    func testAnAnimatedHeightGrowsAroundItsAnchor() throws {
        for (anchor, part) in [("top", 0.0), ("center", 0.5), ("bottom", 1.0)] {
            let shown = try box(anchor, "height", [0, 80], at: 0.5), look = shown.now.frame, model = shown.look.frame
            XCTAssertEqual(look.w, 40, accuracy: 0.01, anchor)
            XCTAssertEqual(look.y + look.w * part, model.y + model.w * part, accuracy: 1e-6, anchor)
            XCTAssertEqual(look.x, model.x, anchor)
        }
    }

    func testASizeNeverGoesBelowZero() throws {
        let look = try box("center", "width", [-60, -20], at: 0.5).now
        XCTAssertEqual(look.frame.z, 0)
        XCTAssertEqual(look.size.width, 0)
    }
}
