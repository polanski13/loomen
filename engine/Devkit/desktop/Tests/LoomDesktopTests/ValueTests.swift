@testable import LoomDesktop
import LoomCore
import XCTest

final class ValueTests: XCTestCase {
    func testEverythingWrittenIsReadBack() {
        let value: Value = .record([
            "title": .string("Read \"all\" \\ 👋\n\u{1}"), "id": .list([.int(-3), .double(0.25), .null]), "on": .bool(true), "empty": .record([:] as [String: Value]), "none": .list([]),
        ])
        XCTAssertEqual(LoomJSON.decodeUTF8(Data(value.json.utf8), maxBytes: 4096, maxNodes: 100), value)
        XCTAssertEqual(Value.double(.infinity).json, "null")
    }

    func testNumbersKeepTheirKind() {
        for value in [Value.int(5), .double(1.5), .double(1e-9), .double(1e21), .string("5")] {
            XCTAssertEqual(LoomJSON.decodeUTF8(Data("[\(value.json)]".utf8), maxBytes: 100, maxNodes: 5)?.asList?.first?.asDouble, value.asDouble)
        }
    }
}
