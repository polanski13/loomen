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

    private func drawn(_ body: () throws -> Void) throws -> [String] {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("drawn-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        fflush(stdout)
        let kept = dup(STDOUT_FILENO), into = open(file.path, O_CREAT | O_WRONLY | O_TRUNC, 0o600)
        dup2(into, STDOUT_FILENO)
        defer { close(into); close(kept) }
        do { try body() } catch { fflush(stdout); dup2(kept, STDOUT_FILENO); throw error }
        fflush(stdout)
        dup2(kept, STDOUT_FILENO)
        return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    private func stencil(_ mask: String, within: Bool = false) throws -> (commands: [String], painted: Bool)? {
        let screen = try Screen(document: LoomCompiler.compile("ZStack { Rect().frame(width: 60, height: 40).mask(\(mask)).id(\"plate\") }"), title: "", size: size, state: [:])
        let plate = try find(screen.session.layout(in: size), "plate")
        guard Stencil.known(plate.style.mask) else { return nil }
        var painted = false
        let commands = try drawn { painted = screen.painter.stencil(plate.style.mask, Canvas(), Ink(0, 0, 0, 1), CGRect(x: 0, y: 0, width: 60, height: 40), within: within) }
        return (commands, painted)
    }

    func testACircleKeepsItsShapeInTheMiddleOfAWideView() throws {
        let circle = try XCTUnwrap(stencil("\"circle\"")).commands, capsule = try XCTUnwrap(stencil("\"capsule\"")).commands
        XCTAssertEqual(circle, try drawn { Canvas().fill(CGRect(x: 10, y: 0, width: 40, height: 40), Radii(20), Ink(0, 0, 0, 1)) })
        XCTAssertEqual(capsule, try drawn { Canvas().fill(CGRect(x: 0, y: 0, width: 60, height: 40), Radii(20), Ink(0, 0, 0, 1)) })
        XCTAssertFalse(circle.isEmpty)
        XCTAssertNotEqual(circle, capsule)
    }

    func testAPathMaskStaysInThePointsOfItsView() throws {
        let filled = try XCTUnwrap(stencil("path: \"M10 5 L30 5 L30 25 Z\"")).commands
        XCTAssertEqual(filled.filter { !$0.hasPrefix("fill") }, ["path", "move 10.000 5.000", "line 30.000 5.000", "line 30.000 25.000", "close"])
        XCTAssertEqual(filled.last?.hasSuffix(" 0"), true)
        XCTAssertEqual(try stencil("path: \"M10 5 L30 5 L30 25 Z\", fillRule: \"evenOdd\"")?.commands.last?.hasSuffix(" 1"), true)
        let line = try XCTUnwrap(stencil("path: \"M10 5 L30 5\", stroke: 3, cap: \"round\", join: \"bevel\"")).commands
        XCTAssertEqual(line.last?.hasPrefix("stroke "), true)
        XCTAssertEqual(line.last?.hasSuffix(" 3.000 1 2"), true)
    }

    func testOnlyAFilledPathInsideItsViewIsPaintedWithoutALayer() throws {
        XCTAssertEqual(try stencil("path: \"M0 0 L60 0 L60 40 Z\"", within: true)?.painted, true)
        XCTAssertEqual(try stencil("\"circle\"", within: true)?.painted, true)
        for mask in ["path: \"M0 0 L61 0 L60 40 Z\"", "path: \"M0 0 L60 0\", stroke: 2"] {
            let made = try XCTUnwrap(stencil(mask, within: true), mask)
            XCTAssertFalse(made.painted, mask)
            XCTAssertEqual(made.commands, [], mask)
        }
    }

    func testAPathThatDrawsNothingHidesItsView() throws {
        for path in ["", "nonsense"] {
            for within in [true, false] {
                let made = try XCTUnwrap(stencil("path: \"\(path)\"", within: within), path)
                XCTAssertTrue(made.painted, path)
                XCTAssertEqual(made.commands, [], path)
            }
        }
    }

    func testUnknownMasksChangeNothing() throws {
        for mask in ["\"\"", "\"shimmer\"", "path: \"M1 1 L9 9\", outline: [2, 1]", "image: \"nothing\""] { XCTAssertNil(try stencil(mask), mask) }
    }

    func testAMaskedBoxIsPaintedInTheShapeOfItsMask() throws {
        func frame(_ mask: String) throws -> [String] {
            let screen = try Screen(document: LoomCompiler.compile("ZStack { Rect().background(\"#ff0000\").frame(width: 60, height: 40)\(mask) }"), title: "", size: size, state: [:])
            return try drawn { screen.frame(size, scale: 1, time: 0) }
        }
        let whole = try frame(""), cut = try frame(".mask(path: \"M10 5 L30 5 L30 25 Z\")")
        XCTAssertFalse(whole.contains("path"))
        XCTAssertTrue(cut.contains("path"))
        XCTAssertEqual(cut.filter { $0.hasPrefix("line") }.count, 2)
        XCTAssertEqual(cut.count - 6, whole.count - 1, "the box itself is still painted")
    }

    func testOnlyABareBoxIsPlain() throws {
        func plain(_ view: String) throws -> Bool { Stencil.plain(try find(root("ZStack { \(view).id(\"plate\") }"), "plate")) }
        XCTAssertTrue(try plain("Rect().background(\"#ff0000\").frame(width: 60, height: 40)"))
        for view in ["Rect().border(\"#ff0000\", 1)", "Rect().shadow(4)", "Rect().gradient(colors: [\"#ff0000\", \"#00ff00\"], angle: 90)", "Text(\"a\")", "ZStack { Text(\"a\") }"] {
            XCTAssertFalse(try plain("\(view).frame(width: 60, height: 40)"), view)
        }
    }

    func testTheEndsOfALine() {
        XCTAssertEqual([nil, "", "butt", "miter", "round", "square", "bevel"].map(Stencil.end), [0, 0, 0, 0, 1, 2, 2])
    }
}
