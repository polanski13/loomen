public struct CharacterSet: Hashable, Sendable {
    private enum Rule: Hashable, Sendable { case scalars(Set<Unicode.Scalar>), whitespacesAndNewlines, whitespaces, newlines, alphanumerics, decimalDigits, letters }

    public static let whitespacesAndNewlines = CharacterSet(rule: .whitespacesAndNewlines)
    public static let whitespaces = CharacterSet(rule: .whitespaces)
    public static let newlines = CharacterSet(rule: .newlines)
    public static let alphanumerics = CharacterSet(rule: .alphanumerics)
    public static let decimalDigits = CharacterSet(rule: .decimalDigits)
    public static let letters = CharacterSet(rule: .letters)
    public static let urlHostAllowed = CharacterSet(charactersIn: unreserved + "!$&'()*+,;=:[]")
    public static let urlPathAllowed = CharacterSet(charactersIn: unreserved + "!$&'()*+,;:=@/")
    public static let urlQueryAllowed = CharacterSet(charactersIn: unreserved + "!$&'()*+,;:=@/?")
    public static let urlFragmentAllowed = urlQueryAllowed

    private static let unreserved = "-._~0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

    private let rule: Rule

    private init(rule: Rule) { self.rule = rule }

    public init(charactersIn text: String) { rule = .scalars(Set(text.unicodeScalars)) }

    public func subtracting(_ other: CharacterSet) -> CharacterSet {
        guard case let .scalars(kept) = rule else { preconditionFailure("only listed characters can be subtracted from") }
        return CharacterSet(rule: .scalars(kept.filter { !other.contains($0) }))
    }

    public func contains(_ scalar: Unicode.Scalar) -> Bool {
        switch rule {
        case let .scalars(listed): return listed.contains(scalar)
        case .newlines: return Self.isNewline(scalar)
        case .whitespaces: return Self.isSpace(scalar)
        case .whitespacesAndNewlines: return Self.isSpace(scalar) || Self.isNewline(scalar)
        case .decimalDigits: return scalar.properties.generalCategory == .decimalNumber
        case .letters: return Self.isLetter(scalar.properties.generalCategory)
        case .alphanumerics:
            switch scalar.properties.generalCategory {
            case .decimalNumber, .letterNumber, .otherNumber: return true
            case let category: return Self.isLetter(category)
            }
        }
    }

    private static func isNewline(_ scalar: Unicode.Scalar) -> Bool {
        (0x0a...0x0d).contains(scalar.value) || scalar.value == 0x85 || scalar.value == 0x2028 || scalar.value == 0x2029
    }

    private static func isSpace(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 9 || scalar.value == 0x200b || scalar.properties.generalCategory == .spaceSeparator
    }

    private static func isLetter(_ category: Unicode.GeneralCategory) -> Bool {
        switch category {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }
}

public enum ComparisonResult: Int, Sendable { case orderedAscending = -1, orderedSame, orderedDescending }

public struct StringCompareOptions: OptionSet, Sendable {
    public static let literal = StringCompareOptions(rawValue: 2)
    public static let backwards = StringCompareOptions(rawValue: 4)
    public static let regularExpression = StringCompareOptions(rawValue: 1024)

    public let rawValue: UInt

    public init(rawValue: UInt) { self.rawValue = rawValue }
}

extension StringProtocol {
    public func trimmingCharacters(in set: CharacterSet) -> String {
        let scalars = unicodeScalars
        guard let first = scalars.firstIndex(where: { !set.contains($0) }), let last = scalars.lastIndex(where: { !set.contains($0) }) else { return "" }
        return String(String.UnicodeScalarView(scalars[first...last]))
    }

    public func range<Target: StringProtocol>(of target: Target, options: StringCompareOptions = [], range: Range<Index>? = nil) -> Range<Index>? {
        let bounds = range ?? startIndex..<endIndex
        if options.contains(.regularExpression) {
            guard let match = NSRegularExpression.ranges(of: String(target), in: String(self[bounds])).first else { return nil }
            let lower = utf16.index(bounds.lowerBound, offsetBy: match.location)
            return lower..<utf16.index(lower, offsetBy: match.length)
        }
        guard options.contains(.literal) else {
            guard options.contains(.backwards) else { return self[bounds].firstRange(of: target) }
            return self[bounds].place(Search.last(target, in: self[bounds]))
        }
        let wanted = Array(target.utf8), source = Array(utf8[bounds])
        return self[bounds].place(options.contains(.backwards) ? Search.last(wanted, in: source) : Search.first(wanted, in: source, from: 0))
    }

    public func firstRange<Target: StringProtocol>(of target: Target) -> Range<Index>? { place(Search.first(target, in: self, lines: .whole)) }

    func place(_ range: Range<Int>?) -> Range<Index>? {
        guard let range else { return nil }
        let lower = utf8.index(startIndex, offsetBy: range.lowerBound)
        return lower..<utf8.index(lower, offsetBy: range.count)
    }

    public func rangeOfCharacter(from set: CharacterSet, options: StringCompareOptions = [], range: Range<Index>? = nil) -> Range<Index>? {
        let bounds = range ?? startIndex..<endIndex, scalars = unicodeScalars[bounds]
        guard let index = options.contains(.backwards) ? scalars.lastIndex(where: set.contains) : scalars.firstIndex(where: set.contains) else { return nil }
        return index..<unicodeScalars.index(after: index)
    }

    public func replacingOccurrences<Target: StringProtocol, Replacement: StringProtocol>(of target: Target, with replacement: Replacement) -> String {
        let source = Array(utf8), inserted = Array(replacement.utf8), matches = Search.all(target, in: self)
        guard !matches.isEmpty else { return String(self) }
        var output: [UInt8] = [], copied = 0
        output.reserveCapacity(source.count)
        for match in matches {
            output.append(contentsOf: source[copied..<match.lowerBound])
            output.append(contentsOf: inserted)
            copied = match.upperBound
        }
        output.append(contentsOf: source[copied...])
        return String(decoding: output, as: UTF8.self)
    }

    public func components<Separator: StringProtocol>(separatedBy separator: Separator) -> [String] {
        let source = Array(utf8)
        var parts: [String] = [], start = 0
        for match in Search.all(separator, in: self) {
            parts.append(String(decoding: source[start..<match.lowerBound], as: UTF8.self))
            start = match.upperBound
        }
        return parts + [String(decoding: source[start...], as: UTF8.self)]
    }

    public func components(separatedBy set: CharacterSet) -> [String] {
        unicodeScalars.split(omittingEmptySubsequences: false) { set.contains($0) }.map { String(String.UnicodeScalarView($0)) }
    }

    public func contains<Other: StringProtocol>(_ other: Other) -> Bool { other.isEmpty || firstRange(of: other) != nil }

    public func caseInsensitiveCompare<Other: StringProtocol>(_ other: Other) -> ComparisonResult {
        let left = Search.folded(self), right = Search.folded(other)
        return left == right ? .orderedSame : left < right ? .orderedAscending : .orderedDescending
    }

    public func addingPercentEncoding(withAllowedCharacters allowed: CharacterSet) -> String? {
        let hex = Array("0123456789ABCDEF".utf8)
        var output: [UInt8] = []
        for scalar in unicodeScalars {
            for byte in UTF8.encode(scalar) ?? UTF8.encodedReplacementCharacter {
                if scalar.isASCII && allowed.contains(scalar) { output.append(byte) } else { output += [37, hex[Int(byte >> 4)], hex[Int(byte & 15)]] }
            }
        }
        return String(decoding: output, as: UTF8.self)
    }

    public var capitalized: String {
        var output = "", inWord = false
        for scalar in unicodeScalars {
            let properties = scalar.properties
            if properties.isCaseIgnorable, scalar == "'" || (properties.generalCategory != .otherPunctuation && properties.generalCategory != .initialPunctuation) {
                output.unicodeScalars.append(scalar)
            } else {
                output += inWord ? properties.lowercaseMapping : properties.titlecaseMapping
                inWord = properties.isCased
            }
        }
        return output
    }
}

extension String {
    public enum Encoding: Sendable { case utf8 }

    public init?<Bytes: Sequence>(data: Bytes, encoding: Encoding) where Bytes.Element == UInt8 {
        self.init(validating: Array(data), as: UTF8.self)
    }

    public init?<Bytes: Sequence>(bytes: Bytes, encoding: Encoding) where Bytes.Element == UInt8 { self.init(data: bytes, encoding: encoding) }
    public init(utf16CodeUnits units: [UInt16], count: Int) { self.init(decoding: units.prefix(count), as: UTF16.self) }

    public func data(using encoding: Encoding) -> Data? { Data(utf8) }
}
