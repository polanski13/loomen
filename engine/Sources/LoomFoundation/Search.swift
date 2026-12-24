enum Search {
    enum Lines { case whole, split }

    static func first(_ wanted: [UInt8], in source: [UInt8], from start: Int) -> Range<Int>? {
        guard let head = wanted.first, source.count - start >= wanted.count else { return nil }
        return (start...(source.count - wanted.count)).first { source[$0] == head && matches(wanted, in: source, at: $0) }.map { $0..<$0 + wanted.count }
    }

    static func last(_ wanted: [UInt8], in source: [UInt8]) -> Range<Int>? {
        guard !wanted.isEmpty, source.count >= wanted.count else { return nil }
        return (0...(source.count - wanted.count)).last { matches(wanted, in: source, at: $0) }.map { $0..<$0 + wanted.count }
    }

    static func first<Target: StringProtocol, Text: StringProtocol>(_ target: Target, in text: Text, lines: Lines) -> Range<Int>? {
        let wanted = Array(target.utf8), source = Array(text.utf8)
        if isPlain(wanted, lines), isPlain(source, lines) { return first(wanted, in: source, from: 0) }
        return next(characters(target, lines), in: text, from: text.startIndex, lines).map { offsets($0, in: text, after: text.startIndex, at: 0) }
    }

    static func last<Target: StringProtocol, Text: StringProtocol>(_ target: Target, in text: Text) -> Range<Int>? {
        let wanted = Array(target.utf8), source = Array(text.utf8)
        if isPlain(wanted, .split), isPlain(source, .split) { return last(wanted, in: source) }
        let pieces = characters(target, .split)
        var lower = text.endIndex
        while lower > text.startIndex, !pieces.isEmpty {
            lower = isLineEnd(text.unicodeScalars[text.unicodeScalars.index(before: lower)]) ? text.unicodeScalars.index(before: lower) : text.index(before: lower)
            if let upper = end(of: pieces, in: text, at: lower, .split) { return offsets(lower..<upper, in: text, after: text.startIndex, at: 0) }
        }
        return nil
    }

    static func all<Target: StringProtocol, Text: StringProtocol>(_ target: Target, in text: Text) -> [Range<Int>] {
        let wanted = Array(target.utf8), source = Array(text.utf8)
        var found: [Range<Int>] = []
        if isPlain(wanted, .split), isPlain(source, .split) {
            while let match = first(wanted, in: source, from: found.last?.upperBound ?? 0) { found.append(match) }
            return found
        }
        let pieces = characters(target, .split)
        var cursor = text.startIndex
        while let match = next(pieces, in: text, from: cursor, .split) {
            found.append(offsets(match, in: text, after: cursor, at: found.last?.upperBound ?? 0))
            cursor = match.upperBound
        }
        return found
    }

    static func folded<Text: StringProtocol>(_ text: Text) -> String {
        text.unicodeScalars.reduce(into: "") { $0 += $1 == "\u{131}" ? "\u{131}" : $1.properties.uppercaseMapping.lowercased() }
    }

    private static func isPlain(_ bytes: [UInt8], _ lines: Lines) -> Bool {
        bytes.allSatisfy { ($0 < 0xCC && ($0 != 13 || lines == .split)) || (0xCE...0xD1).contains($0) || (0xD3...0xD5).contains($0) }
    }

    private static func isLineEnd(_ scalar: Unicode.Scalar) -> Bool { scalar == "\r" || scalar == "\n" }

    private static func character<Text: StringProtocol>(in text: Text, at index: Text.Index, _ lines: Lines) -> (Character, after: Text.Index) {
        if lines == .split, isLineEnd(text.unicodeScalars[index]) { return (Character(text.unicodeScalars[index]), text.unicodeScalars.index(after: index)) }
        return (text[index], text.index(after: index))
    }

    private static func characters<Text: StringProtocol>(_ text: Text, _ lines: Lines) -> [Character] {
        var output: [Character] = [], index = text.startIndex
        while index < text.endIndex {
            let (piece, after) = character(in: text, at: index, lines)
            output.append(piece)
            index = after
        }
        return output
    }

    private static func next<Text: StringProtocol>(_ pieces: [Character], in text: Text, from start: Text.Index, _ lines: Lines) -> Range<Text.Index>? {
        guard let head = pieces.first else { return nil }
        var lower = start
        while lower < text.endIndex {
            let (piece, after) = character(in: text, at: lower, lines)
            if piece == head, let upper = end(of: pieces, in: text, at: lower, lines) { return lower..<upper }
            lower = after
        }
        return nil
    }

    private static func end<Text: StringProtocol>(of pieces: [Character], in text: Text, at start: Text.Index, _ lines: Lines) -> Text.Index? {
        var index = start
        for piece in pieces {
            guard index < text.endIndex else { return nil }
            let (found, after) = character(in: text, at: index, lines)
            guard found == piece else { return nil }
            index = after
        }
        return index
    }

    private static func offsets<Text: StringProtocol>(_ range: Range<Text.Index>, in text: Text, after start: Text.Index, at base: Int) -> Range<Int> {
        let lower = base + text.utf8.distance(from: start, to: range.lowerBound)
        return lower..<lower + text.utf8.distance(from: range.lowerBound, to: range.upperBound)
    }

    private static func matches(_ wanted: [UInt8], in source: [UInt8], at index: Int) -> Bool {
        for offset in wanted.indices where source[index + offset] != wanted[offset] { return false }
        return true
    }
}
