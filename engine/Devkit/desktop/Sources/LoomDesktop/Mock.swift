import CLoomHost
import Foundation
import LoomCore

struct Scenario {
    var state: [String: Value] = [:]
    var update: [String: Value] = [:]
    var libraries: [String: Value] = [:]
    var strings: [String: Value] = [:]
    var calls: [(name: String, arguments: [Value])] = []
    var theme: String?
    var rightToLeft = false
    var width: Double?
    var height: Double?

    init(_ file: URL?, name: String?) throws {
        guard let file else {
            if let name { throw Failure("no mock file for scenario \(name)") }
            return
        }
        var fields = try Value.file(file)
        let variants = fields.removeValue(forKey: "scenarios")?.fields ?? [:]
        apply(fields)
        guard let name else { return }
        guard let variant = variants[name]?.fields else {
            throw Failure("no scenario \(name) in \(file.lastPathComponent); available: \(variants.keys.sorted().joined(separator: ", "))")
        }
        apply(variant)
    }

    private mutating func apply(_ fields: [String: Value]) {
        func merge(_ old: Value, _ new: Value) -> Value {
            guard let a = old.fields, let b = new.fields else { return new }
            return .record(a.merging(b, uniquingKeysWith: merge))
        }
        state.merge(fields["state"]?.fields ?? [:], uniquingKeysWith: merge)
        update.merge(fields["update"]?.fields ?? [:], uniquingKeysWith: merge)
        libraries.merge(fields["libraries"]?.fields ?? [:]) { $1 }
        strings.merge(fields["strings"]?.fields ?? [:]) { $1 }
        if let actions = fields["actions"]?.asList {
            calls = actions.compactMap { action in
                guard let call = action.fields?["handle"]?.fields, let name = call["name"]?.asString else { return nil }
                return (name, call["args"]?.asList ?? [])
            }
        }
        theme = fields["theme"]?.asString ?? theme
        if let direction = fields["direction"]?.asString { rightToLeft = direction == "rtl" }
        width = fields["width"]?.asDouble ?? width
        height = fields["height"]?.asDouble ?? height
    }
}

extension Value {
    var json: String {
        switch self {
        case .null: return "null"
        case let .bool(on): return on ? "true" : "false"
        case let .int(number): return String(number)
        case let .double(number): return number.isFinite ? "\(number)" : "null"
        case let .list(items): return "[" + items.map(\.json).joined(separator: ",") + "]"
        case .record: return "{" + (fields ?? [:]).sorted { $0.key < $1.key }.map { Self.quoted($0.key) + ":" + $0.value.json }.joined(separator: ",") + "}"
        default: return Self.quoted(text)
        }
    }

    private static func quoted(_ text: String) -> String {
        let hex = Array("0123456789abcdef".unicodeScalars)
        var line = "\"".unicodeScalars
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"", "\\": line.append(contentsOf: ["\\", scalar])
            case _ where scalar.value < 32: line.append(contentsOf: ["\\", "u", "0", "0", hex[Int(scalar.value >> 4)], hex[Int(scalar.value & 15)]])
            default: line.append(scalar)
            }
        }
        line.append("\"")
        return String(line)
    }

    var fields: [String: Value]? {
        guard case let .record(record) = self else { return nil }
        return Dictionary(uniqueKeysWithValues: record.map { ($0.key, $0.value) })
    }

    var asFlag: Bool? {
        if case let .bool(flag) = self { return flag }
        return nil
    }

    static func json(_ file: URL) throws -> Value {
        guard let value = LoomJSON.decodeUTF8(try Data(contentsOf: file), maxBytes: 64 << 20, maxNodes: 2_000_000, maxDepth: 48) else { throw Failure("\(file.path): bad JSON") }
        return value
    }

    static func file(_ file: URL) throws -> [String: Value] {
        guard let fields = try json(file).fields else { throw Failure("\(file.path): expected a JSON object") }
        return fields
    }

    static func record(_ fields: [String: Value]) -> Value { .record(LoomRecord(fields)) }
}

final class Clock {
    private final class Entry {
        let due: Double
        let order: Int
        var work: (() -> Void)?

        init(_ due: Double, _ order: Int, _ work: @escaping () -> Void) {
            self.due = due
            self.order = order
            self.work = work
        }
    }

    var uptime: () -> Double = { ProcessInfo.processInfo.systemUptime }
    private var advanced = 0.0
    private var advancedAt: Double?
    var now: Double { advanced + (advancedAt.map { uptime() - $0 } ?? 0) }
    private var entries: [Entry] = []
    private var order = 0

    var next: Double? {
        entries.removeAll { $0.work == nil }
        return entries.map(\.due).min()
    }

    @discardableResult
    func schedule(_ delay: Double, _ work: @escaping () -> Void) -> () -> Void {
        order += 1
        let entry = Entry(now + max(0, delay), order, work)
        entries.append(entry)
        loom_host_wake(max(0, delay))
        return { [weak entry] in entry?.work = nil }
    }

    func advance(to time: Double) {
        advanced = max(advanced, time)
        advancedAt = uptime()
        let due = entries.filter { $0.due <= advanced }.sorted { ($0.due, $0.order) < ($1.due, $1.order) }
        entries.removeAll { $0.due <= advanced }
        for entry in due { entry.work?() }
    }

    func timer(_ kind: LoomTimerKind, _ seconds: Double, _ fire: @escaping () -> Void) -> () -> Void {
        guard kind == .every else { return schedule(seconds, fire) }
        var cancel: () -> Void = {}
        var stopped = false
        func arm() {
            cancel = schedule(max(0.01, seconds)) {
                guard !stopped else { return }
                arm()
                fire()
            }
        }
        arm()
        return {
            stopped = true
            cancel()
        }
    }
}

protocol ScreenLibraries: AnyObject {
    func libraries(_ registry: LoomLibraries, for document: Document) -> LoomLibraries
}

final class Mock: ScreenLibraries {
    private struct Response {
        var value: Value?
        var failure: Value?
        var delay = 0.0
        var replies: [[String: Value]] = []
        var publications: [[String: Value]] = []

        init(_ script: Value) {
            guard let fields = script.fields, ["value", "reply", "replies", "publish", "error"].contains(where: { fields[$0] != nil }) else {
                value = script
                return
            }
            value = fields["value"]
            failure = fields["error"]
            delay = (fields["delayMs"]?.asDouble ?? 0) / 1000
            replies = [fields["reply"]].compactMap { $0?.fields } + (fields["replies"]?.asList ?? []).compactMap(\.fields)
            publications = (fields["publish"]?.asList ?? []).compactMap(\.fields)
        }
    }

    var performed: ((String, [Value]) -> Void)?
    struct Question {
        let name: String
        let id: Int
        let args: [Value]
        let replies: Bool
    }

    var waiting: ((Question) -> Void)?
    private var held: [String: [(id: Int, finish: (Value) -> Void)]] = [:]
    private var asked = 0
    private var scripts: [String: Value]
    private let clock: Clock
    private var cursors: [String: Int] = [:]

    init(_ scripts: [String: Value], clock: Clock) {
        self.scripts = scripts
        self.clock = clock
    }

    func teach(_ name: String, _ answers: Value) { scripts[name] = answers }

    func answer(_ name: String, _ value: Value, to id: Int? = nil) -> Bool {
        guard let at = held[name]?.firstIndex(where: { id == nil || $0.id == id }), let question = held[name]?.remove(at: at) else { return false }
        question.finish(value)
        return true
    }

    private func hold(_ name: String, _ arguments: [Value], replies: Bool, _ finish: @escaping (Value) -> Void) -> Int? {
        guard waiting != nil, scripts[name]?.fields?["held"] == .bool(true) else { return nil }
        asked += 1
        held[name, default: []].append((asked, finish))
        waiting?(Question(name: name, id: asked, args: arguments, replies: replies))
        return asked
    }

    private func respond(_ name: String, _ arguments: [Value]) -> Response? {
        guard var script = scripts[name] else {
            Log.note("mock call: \(name)")
            return nil
        }
        if let replies = script.fields?["sequence"]?.asList {
            let index = cursors[name, default: 0]
            cursors[name] = index + 1
            guard let reply = index < replies.count ? replies[index] : replies.last else { return nil }
            script = reply
        } else if let table = script.fields?["byArgument"]?.fields {
            return table[arguments.first?.text ?? ""].map(Response.init)
        }
        return Response(script)
    }

    func libraries(_ registry: LoomLibraries, for document: Document) -> LoomLibraries {
        let result = LoomLibraries().merged(with: registry)
        let missing = Set(registry.unimplemented)
        for name in document.functions where scripts[name] != nil || missing.contains(name) {
            for function in registry.functions(named: name) {
                switch function.kind {
                case .pure:
                    result.implement(name) { [weak self] in self?.respond(name, $0)?.value ?? .null }
                case .action:
                    result.implementAction(name) { [weak self] arguments, call in
                        self?.performed?(name, arguments)
                        if self?.hold(name, arguments, replies: false, { value in
                            if let list = value.asList { call.send(arguments.first?.text ?? "", list) }
                        }) != nil { return }
                        guard let self, let response = self.respond(name, arguments) else { return }
                        for reply in response.replies {
                            guard let handler = reply["handler"]?.asString else { continue }
                            self.clock.schedule((reply["delayMs"]?.asDouble ?? 0) / 1000) {
                                call.send(handler == "$event" ? arguments.first?.text ?? "" : handler, reply["args"]?.asList ?? [])
                            }
                        }
                    }
                case .source:
                    result.implementSource(name) { [weak self] arguments, _, emit in
                        guard let self else { return {} }
                        if let id = self.hold(name, arguments, replies: true, emit) { return { [weak self] in self?.held[name]?.removeAll { $0.id == id } } }
                        guard let response = self.respond(name, arguments) else { return {} }
                        if let value = response.value { emit(value) }
                        let cancels = response.publications.compactMap { publication in
                            publication["value"].map { value in self.clock.schedule((publication["delayMs"]?.asDouble ?? 0) / 1000) { emit(value) } }
                        }
                        return { cancels.forEach { $0() } }
                    }
                case .async:
                    result.implementAsync(name) { [weak self] arguments, call in
                        guard let self else { return }
                        self.performed?(name, arguments)
                        if self.hold(name, arguments, replies: true, { call.reply($0) }) != nil { return call.waiveTimeout() }
                        let response = self.respond(name, arguments)
                        self.clock.schedule(response?.delay ?? 0) {
                            if let failure = response?.failure { call.fail(failure) } else { call.reply(response?.value ?? .null) }
                        }
                    }
                }
            }
        }
        return result
    }
}
