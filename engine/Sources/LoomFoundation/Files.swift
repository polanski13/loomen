public struct URL: Hashable, Sendable, CustomStringConvertible {
    public private(set) var absoluteString: String
    private let isFile: Bool

    public init?(string: String) {
        guard !string.isEmpty else { return nil }
        absoluteString = string
        isFile = false
    }

    public init(fileURLWithPath path: String) {
        let end = path.lastIndex { $0 != "/" }.map(path.index(after:)) ?? path.startIndex
        absoluteString = "file://" + (end == path.startIndex ? "/" : path[..<end])
        isFile = true
    }

    public var scheme: String? {
        guard let end = absoluteString.firstIndex(of: ":"), let first = absoluteString.first, first.isASCII, first.isLetter,
              absoluteString[..<end].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }) else { return nil }
        return String(absoluteString[..<end])
    }

    public var host: String? {
        guard !isFile, rest.hasPrefix("//") else { return nil }
        let name = rest.dropFirst(2).prefix { !"/?#".contains($0) }.split(separator: "@", omittingEmptySubsequences: false).last ?? ""
        let host = name.hasPrefix("[") ? name.dropFirst().prefix { $0 != "]" } : name.prefix { $0 != ":" }
        return host.isEmpty ? nil : String(host)
    }

    private var rest: Substring { scheme.map { absoluteString.dropFirst($0.count + 1) } ?? absoluteString[...] }

    public var path: String {
        precondition(isFile, "only files have a path here")
        return String(absoluteString.dropFirst(7))
    }

    public var pathComponents: [String] { (path.hasPrefix("/") ? ["/"] : []) + path.split(separator: "/").map(String.init) }
    public var lastPathComponent: String { pathComponents.last ?? "" }
    public var pathExtension: String { split.extension }
    public var standardizedFileURL: URL { URL(fileURLWithPath: pathComponents.reduce(into: [String]()) { $1 == ".." ? _ = $0.popLast() : $1 == "." || $1 == "/" ? () : $0.append($1) }.reduce("/") { $0 + ($0 == "/" ? "" : "/") + $1 }) }
    public var description: String { absoluteString }

    private var split: (name: Substring, extension: String) {
        guard let dot = lastPathComponent.lastIndex(of: "."), dot > lastPathComponent.startIndex, !lastPathComponent.hasSuffix("."), lastPathComponent[..<dot].contains(where: { $0 != "." }) else { return (lastPathComponent[...], "") }
        return (lastPathComponent[..<dot], String(lastPathComponent[lastPathComponent.index(after: dot)...]))
    }

    public func resolvingSymlinksInPath() -> URL { self }
    public func appendingPathComponent(_ name: String) -> URL { URL(fileURLWithPath: path + (path.hasSuffix("/") ? "" : "/") + name) }
    public func appendingPathExtension(_ name: String) -> URL { URL(fileURLWithPath: path + "." + name) }
    public func deletingLastPathComponent() -> URL { URL(fileURLWithPath: "/" + pathComponents.dropFirst().dropLast().joined(separator: "/")) }
    public func deletingPathExtension() -> URL { split.extension.isEmpty ? self : URL(fileURLWithPath: String(path.dropLast(split.extension.count + 1))) }
    public mutating func deleteLastPathComponent() { self = deletingLastPathComponent() }
}

public struct FileManager: Sendable {
    public static let `default` = FileManager()

    public func fileExists(atPath path: String) -> Bool { Host.fileSize(path) != nil }
}

public struct MissingFile: Error, CustomStringConvertible {
    public let path: String
    public var description: String { "no file \(path)" }
}

extension Data {
    public init(contentsOf url: URL) throws {
        guard let bytes = Host.file(url.path) else { throw MissingFile(path: url.path) }
        self.init(bytes)
    }
}

extension String {
    public init(contentsOf url: URL, encoding: Encoding) throws {
        guard let bytes = Host.file(url.path), let text = String(bytes: bytes, encoding: encoding) else { throw MissingFile(path: url.path) }
        self = text
    }
}

public struct FileHandle: Sendable {
    public static let standardError = FileHandle()

    public func write(_ data: Data) { _ = Host.text(.log, detail: String(decoding: data, as: UTF8.self)) }
}

public struct IndexSet: Hashable, Sendable {
    private var ranges: [Range<Int>] = []

    public init() {}

    private func start(_ range: Range<Int>) -> Int {
        var low = 0, high = ranges.count
        while low < high {
            let middle = (low + high) / 2
            if ranges[middle].upperBound < range.lowerBound { low = middle + 1 } else { high = middle }
        }
        return low
    }

    public func intersects(integersIn range: Range<Int>) -> Bool {
        ranges[start(range)...].prefix { $0.lowerBound < range.upperBound }.contains { $0.overlaps(range) }
    }

    public mutating func insert(integersIn range: Range<Int>) {
        guard !range.isEmpty else { return }
        let first = start(range), touched = ranges[first...].prefix { $0.lowerBound <= range.upperBound }
        let lower = min(range.lowerBound, touched.first?.lowerBound ?? .max), upper = max(range.upperBound, touched.last?.upperBound ?? .min)
        ranges.replaceSubrange(first..<(first + touched.count), with: [lower..<upper])
    }
}
