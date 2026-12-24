import Foundation
@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class MaskTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func root(_ source: String) throws -> Element {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen.session.layout(in: size)
    }

    private func find(_ root: Element, _ id: String) throws -> Element {
        try XCTUnwrap(root.style.id == id ? root : root.first { $0.style.id == id }, id)
    }

    func testTheContentOfAMaskIsFoundAndKeepsItsPlace() throws {
        let root = try root("ZStack { Rect().frame(width: 60, height: 40).mask { Circle().frame(width: 40, height: 40).id(\"hole\") }.id(\"plate\") }")
        let plate = try find(root, "plate"), hole = try find(root, "hole"), mask = try XCTUnwrap(Painter.mask(plate))
        XCTAssertTrue(mask === hole || mask.first { $0 === hole } != nil)
        XCTAssertEqual(Double(mask.frame.midX), Double(plate.frame.width) / 2, accuracy: 0.5)
        XCTAssertEqual(Double(mask.frame.midY), Double(plate.frame.height) / 2, accuracy: 0.5)
    }

    func testAMaskDoesNotChangeTheSizeOfWhatItCovers() throws {
        let bare = try find(root("ZStack { Rect().frame(width: 60, height: 40).id(\"plate\") }"), "plate")
        let covered = try find(root("ZStack { Rect().frame(width: 60, height: 40).mask { Rect().frame(width: 150, height: 90) }.id(\"plate\") }"), "plate")
        XCTAssertEqual(bare.frame, covered.frame)
    }

    func testPlainViewsHaveNoMask() throws {
        let root = try root("ZStack { VStack { Rect().frame(width: 60, height: 40) }.id(\"plate\") }")
        XCTAssertNil(Painter.mask(try find(root, "plate")))
        XCTAssertNil(Painter.mask(root))
    }
}
