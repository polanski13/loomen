@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class HeldAnswerTests: XCTestCase {
    private let source = """
    import ui
    state heard = []
    on later() { let sure = await ui.confirm("Sure?", "It stays", "Yes")
        heard = heard + [sure] }
    on named() { ui.confirm("confirmed", "Sure?", "It stays", "Yes") }
    on confirmed() { heard = heard + ["confirmed"] }
    Text("\\(count(heard))")
    """
    private var asked: [(args: [Value], replies: Bool)] = []

    private var opened: (mock: Mock, clock: Clock)?

    private func open(held: Bool = true) throws -> (runtime: LoomRuntime, mock: Mock) {
        let ui = LoomLibrary(name: "ui", summary: "Dialogs", functions: [LoomFunction.Kind.action, .async].map { kind in
            LoomFunction("ui.confirm", kind == .action ? ["handler", "title", "text", "ok"] : ["title", "text", "ok"], parameterTypes: [], kind: kind, access: .public, returnType: nil, summary: "Asks")
        })
        let registry = LoomLibraries()
        registry.declare(ui)
        let clock = Clock(), mock = Mock(["ui.confirm": held ? .record(["held": .bool(true)]) : .record(["value": .bool(true)])], clock: clock)
        let document = try LoomCompiler.compile(source, libraries: registry)
        mock.waiting = { [weak self] in self?.asked.append(($0.args, $0.replies)) }
        opened = (mock, clock)
        return (LoomRuntime(document: document, libraries: mock.libraries(registry, for: document)), mock)
    }

    private func ask(_ runtime: LoomRuntime, _ handler: String) {
        XCTAssertTrue(runtime.handle(handler))
        _ = runtime.flush()
    }

    private func heard(_ runtime: LoomRuntime) -> Value? {
        let turn = expectation(description: "the main queue ran")
        DispatchQueue.main.async { turn.fulfill() }
        wait(for: [turn], timeout: 5)
        _ = runtime.flush()
        return runtime.value(of: "heard")
    }

    func testAnAwaitedQuestionWaitsForTheHost() throws {
        let (runtime, mock) = try open()
        XCTAssertTrue(runtime.handle("later", []))
        XCTAssertEqual(asked.map(\.args), [["Sure?", "It stays", "Yes"]])
        XCTAssertEqual(asked.map(\.replies), [true])
        XCTAssertEqual(heard(runtime), [])
        XCTAssertTrue(mock.answer("ui.confirm", .bool(false)))
        XCTAssertEqual(heard(runtime), [.bool(false)])
        XCTAssertFalse(mock.answer("ui.confirm", .bool(true)), "one question has one answer")
    }

    func testANamedHandlerIsCalledOnlyOnAList() throws {
        let (runtime, mock) = try open()
        XCTAssertTrue(runtime.handle("named", []))
        XCTAssertEqual(asked.map(\.replies), [false])
        XCTAssertTrue(mock.answer("ui.confirm", .null))
        XCTAssertEqual(heard(runtime), [], "a refusal is silent")
        XCTAssertTrue(runtime.handle("named", []))
        XCTAssertTrue(mock.answer("ui.confirm", .list([])))
        XCTAssertEqual(heard(runtime), ["confirmed"])
    }

    func testAnswersComeInTheOrderOfTheQuestions() throws {
        let (runtime, mock) = try open()
        for _ in 0..<3 { XCTAssertTrue(runtime.handle("later", [])) }
        for answer in [true, false, true] { XCTAssertTrue(mock.answer("ui.confirm", .bool(answer))) }
        XCTAssertEqual(heard(runtime), [.bool(true), .bool(false), .bool(true)])
    }

    func testTheEngineLimitsOpenQuestions() throws {
        let (runtime, mock) = try open()
        for _ in 0..<40 { XCTAssertTrue(runtime.handle("later", [])) }
        XCTAssertEqual(asked.count, 8)
    }

    func testNothingIsHeldUnlessItIsAskedFor() throws {
        let (runtime, mock) = try open(held: false)
        XCTAssertTrue(runtime.handle("later", []))
        XCTAssertEqual(asked.count, 0)
        XCTAssertFalse(mock.answer("ui.confirm", .bool(true)))
        XCTAssertFalse(mock.answer("nobody", .null))
    }

    func testAnswersFindTheirQuestionByNumber() throws {
        let (runtime, mock) = try open()
        var numbers: [Int] = []
        mock.waiting = { numbers.append($0.id) }
        for _ in 0..<2 { XCTAssertTrue(runtime.handle("later", [])) }
        XCTAssertEqual(Set(numbers).count, 2)
        XCTAssertFalse(mock.answer("ui.confirm", .bool(true), to: 900))
        XCTAssertTrue(mock.answer("ui.confirm", .bool(true), to: numbers[1]))
        XCTAssertFalse(mock.answer("ui.confirm", .bool(true), to: numbers[1]))
        XCTAssertTrue(mock.answer("ui.confirm", .bool(false), to: numbers[0]))
        XCTAssertEqual(Set(heard(runtime)?.asList?.map(\.text) ?? []), ["true", "false"])
    }

    func testAStateWaitsForItsOwnAnswerAndForgetsTheOldOne() throws {
        let registry = LoomLibraries()
        registry.declare(LoomLibrary(name: "shop", summary: "Rows", functions: [LoomFunction("shop.rows", ["query"], parameterTypes: [], kind: .source, access: .public, summary: "Rows")]))
        let mock = Mock(["shop.rows": .record(["held": .bool(true)])], clock: Clock())
        var numbers: [Int] = [], asked: [String] = []
        mock.waiting = { numbers.append($0.id); asked.append($0.args.first?.text ?? "") }
        let document = try LoomCompiler.compile("import shop\nstate query = \"a\"\nstate rows = [] from shop.rows(query)\non look(next) { query = next }\nText(\"\\(count(rows))\")", libraries: registry)
        let runtime = LoomRuntime(document: document, libraries: mock.libraries(registry, for: document))
        runtime.activateSources()
        _ = runtime.flush()
        XCTAssertEqual(asked, ["a"])
        guard numbers.count == 1 else { return }
        XCTAssertTrue(runtime.handle("look", [.string("b")]))
        _ = runtime.flush()
        XCTAssertEqual(asked, ["a", "b"])
        guard numbers.count == 2 else { return }
        XCTAssertFalse(mock.answer("shop.rows", .list([.int(1)]), to: numbers[0]), "the old question is gone")
        XCTAssertTrue(mock.answer("shop.rows", .list([.int(1), .int(2)]), to: numbers[1]))
        let turn = expectation(description: "the main queue ran")
        DispatchQueue.main.async { turn.fulfill() }
        wait(for: [turn], timeout: 5)
        _ = runtime.flush()
        XCTAssertEqual(runtime.value(of: "rows"), .list([.int(1), .int(2)]))
    }
}
