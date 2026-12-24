@testable import LoomDesktop
import LoomCore
import XCTest

final class TokensTests: XCTestCase {
    func testChipsNeverOverlapOrLeaveTheField() {
        var state: UInt64 = 42
        func random(_ limit: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(state >> 33) % limit
        }
        for _ in 0..<2000 {
            let width = CGFloat(200 + random(400)), widths = (0..<random(12)).map { _ in CGFloat(40 + random(Int(width) - 50)) }
            let placed = Tokens.place(widths, within: width), frames = zip(placed.origins, widths).map { CGRect(x: $0.x, y: $0.y, width: $1, height: Tokens.height) }
            XCTAssertEqual(frames.count, widths.count)
            for (index, frame) in frames.enumerated() {
                XCTAssertGreaterThanOrEqual(frame.minX, Tokens.gap.width)
                if frame.minX > Tokens.gap.width { XCTAssertLessThanOrEqual(frame.maxX, width) }
                for other in frames[(index + 1)...] { XCTAssertFalse(frame.intersects(other)) }
            }
            XCTAssertGreaterThanOrEqual(width - placed.end.x, min(80, width / 3))
            XCTAssertGreaterThanOrEqual(placed.height, max(30, placed.end.y + Tokens.height))
        }
    }

    func testNewChipPopsAndOthersSlide() throws {
        let type = try Typesetter(palette: Palette(file: nil, name: "Day"), images: Images(icons: nil, media: nil))
        let title = type.line("Mira", Face(family: "", size: 14, weight: 400), .clear)
        func chip(_ id: Int, _ x: CGFloat) -> Tokens.Chip { Tokens.Chip(id: id, title: title, frame: CGRect(x: x, y: 4, width: 60, height: 22)) }
        var pops = Pops()
        pops.show([chip(1, 5), chip(2, 70)], at: 0, animated: true)
        XCTAssertFalse(pops.live)
        pops.show([chip(2, 5), chip(3, 70)], at: 1, animated: true)
        XCTAssertTrue(pops.live)
        XCTAssertEqual(pops.look(chip(2, 5), at: 1).origin.x, 70, accuracy: 1e-6)
        XCTAssertEqual(pops.look(chip(3, 70), at: 1).scale, Pops.small, accuracy: 1e-6)
        XCTAssertEqual(pops.look(chip(3, 70), at: 1).opacity, 0, accuracy: 1e-6)
        pops.show([chip(2, 5), chip(3, 70)], at: 5, animated: true)
        XCTAssertFalse(pops.live)
        XCTAssertEqual(pops.look(chip(2, 5), at: 5).origin.x, 5)
        XCTAssertEqual(pops.look(chip(3, 70), at: 5).scale, 1)
    }
}
