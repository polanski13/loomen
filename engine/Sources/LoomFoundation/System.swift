public class NSObject: Hashable {
    public init() {}
    public static func == (left: NSObject, right: NSObject) -> Bool { left.isEqual(right) }
    public func isEqual(_ other: Any?) -> Bool { (other as? NSObject) === self }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

public final class NSLock: Sendable {
    public init() {}
    public func lock() {}
    public func unlock() {}
    public func `try`() -> Bool { true }
    public func withLock<Result>(_ body: () throws -> Result) rethrows -> Result { try body() }
}

public final class NSRecursiveLock: Sendable {
    public init() {}
    public func lock() {}
    public func unlock() {}
    public func withLock<Result>(_ body: () throws -> Result) rethrows -> Result { try body() }
}

public final class NSCondition: Sendable {
    public init() {}
    public func lock() {}
    public func unlock() {}
    public func wait() { preconditionFailure("nothing else can finish the work on a single thread") }
    public func signal() {}
    public func broadcast() {}
}

public final class Thread {
    public static let current = Thread()
    public static var isMainThread: Bool { true }

    public let threadDictionary = NSMutableDictionary()
}

public final class NSMutableDictionary {
    private var entries: [String: AnyObject] = [:]

    public subscript(key: String) -> AnyObject? {
        get { entries[key] }
        set { entries[key] = newValue }
    }

    public func removeObject(forKey key: String) { entries[key] = nil }
}

public struct ProcessInfo: Sendable {
    public static let processInfo = ProcessInfo()

    public var environment: [String: String] { [:] }
    public var arguments: [String] { [] }
    public var systemUptime: Double { Host.uptime }
}

public struct UUID: Hashable, Sendable, CustomStringConvertible {
    public let uuidString: String

    public init() {
        var high = UInt64.random(in: .min ... .max), low = UInt64.random(in: .min ... .max)
        high = high & 0xffff_ffff_ffff_0fff | 0x4000
        low = low & 0x3fff_ffff_ffff_ffff | 0x8000_0000_0000_0000
        let digits = [high, low].map { word in
            let text = String(word, radix: 16, uppercase: true)
            return String(repeating: "0", count: 16 - text.count) + text
        }.joined()
        let cuts = [0, 8, 12, 16, 20, 32]
        uuidString = zip(cuts, cuts.dropFirst()).map { start, end in String(digits.dropFirst(start).prefix(end - start)) }.joined(separator: "-")
    }

    public var description: String { uuidString }
}

public func autoreleasepool<Result>(invoking body: () throws -> Result) rethrows -> Result { try body() }
