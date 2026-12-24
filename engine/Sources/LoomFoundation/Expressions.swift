public struct NSTextCheckingResult: Sendable {
    public let range: NSRange
}

public final class NSRegularExpression: Sendable {
    public struct MatchingOptions: OptionSet, Sendable {
        public let rawValue: UInt

        public init(rawValue: UInt) { self.rawValue = rawValue }
    }

    public struct Failure: Error {}

    private let pattern: String

    public init(pattern: String) throws {
        guard Host.text(.matches, zone: pattern) != nil else { throw Failure() }
        self.pattern = pattern
    }

    public func enumerateMatches(in text: String, options: MatchingOptions, range: NSRange, using body: (NSTextCheckingResult?, Int, inout Bool) -> Void) {
        var stop = false
        for match in Self.ranges(of: pattern, in: text) where !stop && match.location >= range.location && match.upperBound <= range.upperBound {
            body(NSTextCheckingResult(range: match), 0, &stop)
        }
    }

    static func ranges(of pattern: String, in text: String) -> [NSRange] {
        let numbers = (Host.text(.matches, zone: pattern, detail: text) ?? "").split(separator: " ").compactMap { Int($0) }
        return stride(from: 0, to: numbers.count - 1, by: 2).map { NSRange(location: numbers[$0], length: numbers[$0 + 1]) }
    }
}
