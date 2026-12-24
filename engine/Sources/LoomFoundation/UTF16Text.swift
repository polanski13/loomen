public let NSNotFound = Int.max

public struct NSRange: Hashable, Sendable {
    public var location: Int
    public var length: Int

    public init() { self.init(location: 0, length: 0) }

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }

    public init(_ range: Range<Int>) { self.init(location: range.lowerBound, length: range.count) }

    public init<Text: StringProtocol>(_ range: Range<Text.Index>, in text: Text) {
        location = text.utf16.distance(from: text.startIndex, to: range.lowerBound)
        length = text.utf16.distance(from: range.lowerBound, to: range.upperBound)
    }

    public var lowerBound: Int { location }
    public var upperBound: Int { location + length }

    public func contains(_ index: Int) -> Bool { index >= location && index < upperBound }

    public func intersection(_ other: NSRange) -> NSRange? {
        let start = max(location, other.location), end = min(upperBound, other.upperBound)
        return start < end || (start == end && (length == 0 || other.length == 0)) ? NSRange(location: start, length: end - start) : nil
    }
}

public func NSMaxRange(_ range: NSRange) -> Int { range.upperBound }
public func NSIntersectionRange(_ left: NSRange, _ right: NSRange) -> NSRange { left.intersection(right) ?? NSRange() }

extension Range where Bound == Int {
    public init?(_ range: NSRange) {
        guard range.location != NSNotFound else { return nil }
        self = range.lowerBound..<range.upperBound
    }
}

extension Range where Bound == String.Index {
    public init?(_ range: NSRange, in text: String) {
        let units = text.utf16
        guard range.location >= 0, range.length >= 0, let lower = units.index(units.startIndex, offsetBy: range.location, limitedBy: units.endIndex),
              let upper = units.index(lower, offsetBy: range.length, limitedBy: units.endIndex) else { return nil }
        self = lower..<upper
    }
}

public typealias NSString = String

extension String {
    public init(string: String) { self = string }

    public var length: Int { utf16.count }

    public func character(at index: Int) -> UInt16 { utf16[utf16.index(utf16.startIndex, offsetBy: index)] }
    public func substring(with range: NSRange) -> String { String(self[place(range)]) }
    public func substring(to end: Int) -> String { substring(with: NSRange(location: 0, length: end)) }
    public func substring(from start: Int) -> String { substring(with: NSRange(location: start, length: length - start)) }
    public func isEqual(to other: String) -> Bool { utf8.elementsEqual(other.utf8) }

    public func range(of target: String, options: StringCompareOptions = []) -> NSRange {
        range(of: target, options: options, range: NSRange(location: 0, length: length))
    }

    public func range(of target: String, options: StringCompareOptions = [], range: NSRange) -> NSRange {
        let area = place(range), loose = options.intersection([.literal, .backwards]).isEmpty
        let match = loose ? self[area].place(Search.first(target, in: self[area], lines: .split)) : self.range(of: target, options: options, range: area)
        guard let found = match else { return NSRange(location: NSNotFound, length: 0) }
        return NSRange(location: utf16.distance(from: startIndex, to: found.lowerBound), length: utf16.distance(from: found.lowerBound, to: found.upperBound))
    }

    public func rangeOfComposedCharacterSequence(at index: Int) -> NSRange { ComposedSequences.range(at: index, in: self) }

    public func rangeOfComposedCharacterSequences(for range: NSRange) -> NSRange {
        let length = length
        guard length > 0 else { return range }
        let first = rangeOfComposedCharacterSequence(at: min(range.location, length - 1))
        guard range.length > 0 else { return range.location < length ? first : range }
        let last = rangeOfComposedCharacterSequence(at: range.upperBound - 1)
        return NSRange(location: first.location, length: last.upperBound - first.location)
    }

    private func place(_ range: NSRange) -> Range<Index> {
        let lower = utf16.index(startIndex, offsetBy: range.location)
        return lower..<utf16.index(lower, offsetBy: range.length)
    }
}

public final class NSMutableString {
    public private(set) var text: String

    public init(string: String) { text = string }

    public var length: Int { text.length }

    public func character(at index: Int) -> UInt16 { text.character(at: index) }
    public func substring(with range: NSRange) -> String { text.substring(with: range) }
    public func range(of target: String, options: StringCompareOptions = []) -> NSRange { text.range(of: target, options: options) }
    public func range(of target: String, options: StringCompareOptions = [], range: NSRange) -> NSRange { text.range(of: target, options: options, range: range) }
    public func append(_ other: String) { text += other }
    public func deleteCharacters(in range: NSRange) { replaceCharacters(in: range, with: "") }

    public func replaceCharacters(in range: NSRange, with other: String) {
        let units = text.utf16, lower = units.index(text.startIndex, offsetBy: range.location)
        text.replaceSubrange(lower..<units.index(lower, offsetBy: range.length), with: other)
    }
}

extension String {
    public init(_ source: NSMutableString) { self = source.text }
}
