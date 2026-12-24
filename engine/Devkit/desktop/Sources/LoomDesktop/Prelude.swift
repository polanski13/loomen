import Foundation
import LoomCore

struct Prelude {
    let text: String
    let libraries: LoomLibraries
    private var functions: Table?

    private static var known: [URL: Prelude] = [:]

    static func cached(_ file: URL?) throws -> Prelude {
        guard let file else { return try Prelude(nil) }
        if let made = known[file] { return made }
        let made = try Prelude(file)
        known[file] = made
        return made
    }

    init(_ file: URL?) throws {
        guard let file else {
            text = ""
            libraries = .standard
            return
        }
        let folder = file.deletingLastPathComponent()
        #if LOOM_PLAYER
        text = ""
        #else
        let core = try String(contentsOf: file, encoding: .utf8)
        let sources = { (name: String) -> [URL] in
            let files = try? FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent(name), includingPropertiesForKeys: nil)
            return (files ?? []).filter { $0.pathExtension == "loom" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        for module in sources("modules") {
            LoomHostModules.register("telegram:" + module.deletingPathExtension().lastPathComponent, text: try String(contentsOf: module, encoding: .utf8))
        }
        let families = try sources("families").map {
            LoomPreludeBundle.Family(name: $0.deletingPathExtension().lastPathComponent, text: try String(contentsOf: $0, encoding: .utf8))
        }
        let whole = families.isEmpty || LoomPreludeBundle(core) != nil ? core
            : LoomPreludeBundle(core: core + "\n" + (try Self.forwarding(folder.appendingPathComponent("contracts.json"))), families: families).text
        text = Self.expand(whole)
        #endif
        let catalogue = folder.appendingPathComponent("TelegramLibraries.json")
        #if LOOM_PLAYER
        functions = try Table(beside: catalogue)
        #endif
        libraries = try functions == nil ? Self.registry(catalogue) : .standard
    }

    func libraries(for document: Document) throws -> LoomLibraries {
        guard let functions else { return libraries }
        var found: [String: [LoomFunction]] = [:]
        for name in document.functions {
            guard let lines = functions.bytes(name), let dot = name.firstIndex(of: ".") else { continue }
            found[String(name[..<dot]), default: []] += try Table.parts(lines, 10).map { try Self.function(name, $0) }
        }
        let declared = LoomLibraries()
        for library in LoomLibraries.standard.libraries.values { declared.declare(library) }
        for name in found.keys.sorted() { declared.declare(LoomLibrary(name: name, summary: "", functions: found[name] ?? [])) }
        return LoomLibraries.standard.merged(with: declared)
    }

    private static let kinds: [String: LoomFunction.Kind] = ["action": .action, "async": .async, "pure": .pure, "source": .source]

    static func function(_ name: String, _ line: ArraySlice<UInt8>) throws -> LoomFunction {
        let parts = Table.parts(line, 9), names = { (at: Int) in parts[at].isEmpty ? [] : Table.parts(parts[at], 31).map(Table.text) }
        guard parts.count == 6, let kind = kinds[Table.text(parts[0])], let access = LoomAccess.allCases.first(where: { $0.name == Table.text(parts[1]) }) else {
            throw Failure("bad function declaration \(name)")
        }
        return LoomFunction(name, names(4), parameterTypes: names(5), optional: Int(Table.text(parts[2])) ?? 0, kind: kind, access: access, returnType: Table.filled(parts[3]), summary: "")
    }

    #if !LOOM_PLAYER
    private struct Contracts: Decodable {
        struct Link: Decodable {
            let base, variant, component: String?
            let map: [String: String]?
            let content: Bool?
            let parameters: [String]?
        }

        let contracts: [String: Link]
    }

    private static func forwarding(_ file: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: file.path) else { return "" }
        let links = try JSONDecoder().decode(Contracts.self, from: Data(contentsOf: file)).contracts
        func component(_ name: String) -> String { links[name]?.component ?? name }
        return links.sorted { $0.key < $1.key }.compactMap { name, link -> String? in
            guard let base = link.base, let parameters = link.parameters else { return nil }
            var arguments = parameters.map { parameter -> String in
                let key = String(parameter.prefix { !" =:".contains($0) })
                return "\(link.map?[key] ?? key): \(key)"
            }
            if let variant = link.variant { arguments.append("variant: .\(variant)") }
            let call = "\(component(base))(\(arguments.joined(separator: ", ")))" + (link.content == true ? " { content }" : "")
            return "component \(component(name))(\(parameters.joined(separator: ", "))) { \(call) }\n"
        }.joined()
    }

    private static func expand(_ text: String) -> String {
        guard text.contains("{{") else { return text }
        let alphas = [0.6] + (0...32).map { i -> Double in
            let t = Double(i) / 32
            return 0.6 * (1 - t * t * t * (t * (t * 6 - 15) + 10))
        }
        let colors = "[" + alphas.map { "color(.background, opacity: \($0))" }.joined(separator: ", ") + "]"
        let stops = "[0.0, " + (0...32).map { String(0.4 + 0.6 * Double($0) / 32) }.joined(separator: ", ") + "]"
        return text.replacingOccurrences(of: "{{barFadeColors}}", with: colors).replacingOccurrences(of: "{{barFadeStops}}", with: stops)
    }
    #endif

    private static func registry(_ file: URL) throws -> LoomLibraries {
        guard FileManager.default.fileExists(atPath: file.path) else { return .standard }
        let declared = LoomLibraries()
        for library in LoomLibraries.standard.libraries.values { declared.declare(library) }
        for entry in try Value.json(file).asList ?? [] {
            guard let fields = entry.fields, let name = fields["name"]?.asString, let functions = fields["functions"]?.asList else { throw Failure("bad library declaration") }
            guard fields["scope"]?.asString != "host" else { continue }
            let prefix = name + "."
            declared.declare(LoomLibrary(name: name, summary: fields["summary"]?.asString ?? "", functions: try functions.map { function in
                let f = function.fields ?? [:], own = f["name"]?.asString ?? ""
                func strings(_ key: String) -> [String] { f[key]?.asList?.compactMap(\.asString) ?? [] }
                guard let kind = f["kind"]?.asString.flatMap({ kinds[$0] }), let access = LoomAccess.allCases.first(where: { $0.name == f["access"]?.asString }) else { throw Failure("bad declaration \(own)") }
                return LoomFunction(own.hasPrefix(prefix) ? own : prefix + own, strings("parameters"), parameterTypes: strings("parameterTypes"),
                                    optional: f["optional"]?.asInt ?? 0, kind: kind, access: access, returnType: f["returnType"]?.asString, summary: f["summary"]?.asString ?? "")
            }))
        }
        return LoomLibraries.standard.merged(with: declared)
    }
}

final class Environment: LoomEnvironment {
    var strings = Index<String>()
    var sizes: (String) -> CGSize? = { _ in nil }

    private static var shelf = Shelf<Index<String>>()

    init(_ file: URL?) throws {
        guard let file else { return }
        strings = try Self.shelf.take(file) {
            #if LOOM_PLAYER
            if let table = try Table(beside: file) { return Index(table, Table.text) }
            #endif
            return Index(try Self.parse([UInt8](Data(contentsOf: file))))
        }
    }

    static func parse(_ bytes: [UInt8]) throws -> [String: String] {
        let (quote, slash, line, space, equals, end) = (UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "\n"), UInt8(ascii: " "), UInt8(ascii: "="), UInt8(ascii: ";"))
        var result: [String: String] = [:], at = 0
        func fault() -> Failure { Failure("bad string line \(bytes[..<min(at, bytes.count)].count { $0 == line } + 1)") }
        func pass(_ byte: UInt8) -> Bool {
            while at < bytes.count, bytes[at] == space { at += 1 }
            guard at < bytes.count, bytes[at] == byte else { return false }
            at += 1
            return true
        }
        func text() throws -> String {
            guard pass(quote) else { throw fault() }
            var made: [UInt8] = [], from = at
            while at < bytes.count, bytes[at] != quote, bytes[at] != line {
                guard bytes[at] == slash, at + 1 < bytes.count, let plain = [UInt8(ascii: "n"): line, quote: quote, slash: slash][bytes[at + 1]] else {
                    at += 1
                    continue
                }
                made += bytes[from..<at] + [plain]
                at += 2
                from = at
            }
            defer { at += 1 }
            guard at < bytes.count, bytes[at] == quote else { throw fault() }
            return String(decoding: made.isEmpty ? bytes[from..<at] : (made + bytes[from..<at])[...], as: UTF8.self)
        }
        while at < bytes.count {
            if bytes[at] == quote {
                let key = try text()
                guard pass(equals) else { throw fault() }
                let value = try text()
                guard pass(end) else { throw fault() }
                result[key] = value
            }
            while at < bytes.count, bytes[at] != line { at += 1 }
            at += 1
        }
        return result
    }

    func localized(_ key: String) -> String {
        if let known = strings[key] { return known }
        if key.contains(".") { Log.missing("string", key) }
        return key
    }

    func formatted(_ key: String, _ args: [Value]) -> String? {
        let count = args.first?.asInt, stem = key.hasSuffix("_other") ? String(key.dropLast(6)) : key
        guard let format = count.flatMap({ strings[stem + ($0.magnitude == 1 ? "_one" : "_other")] ?? strings[stem + "_countable"] }) ?? strings[key] else { return nil }
        var out = "", next = 0
        var rest = format[...]
        while let mark = rest.firstIndex(of: "%") {
            out += rest[..<mark]
            rest = rest[rest.index(after: mark)...]
            if rest.first == "%" {
                out += "%"
                rest.removeFirst()
                continue
            }
            var index = next
            if let dollar = rest.firstIndex(of: "$"), let at = Int(rest[..<dollar]) {
                index = at - 1
                rest = rest[rest.index(after: dollar)...]
            } else {
                next += 1
            }
            while rest.first == "l" { rest.removeFirst() }
            if rest.first == "@" || rest.first == "d" { rest.removeFirst() }
            if args.indices.contains(index) { out += args[index].text }
        }
        return out + rest
    }

    func imageSize(_ name: String) -> CGSize? { sizes(name) }
}
