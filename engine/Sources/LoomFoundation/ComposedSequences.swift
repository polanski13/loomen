enum ComposedSequences {
    static func range(at offset: Int, in text: String) -> NSRange {
        let units = text.utf16, scalars = text.unicodeScalars
        var lower = units.index(units.startIndex, offsetBy: offset)
        if UTF16.isTrailSurrogate(units[lower]), lower > units.startIndex { lower = units.index(before: lower) }
        var upper = scalars.index(after: lower)
        while !breaks(text, at: lower) { lower = scalars.index(before: lower) }
        while !breaks(text, at: upper) { upper = scalars.index(after: upper) }
        return NSRange(location: units.distance(from: units.startIndex, to: lower), length: units.distance(from: lower, to: upper))
    }

    private static func breaks(_ text: String, at index: String.Index) -> Bool {
        guard index > text.startIndex, index < text.endIndex else { return true }
        let current = text.unicodeScalars[index]
        if current.isASCII { return !(current.properties.isAlphabetic && linksForward(text[..<index])) }
        if current == "\u{E33}" || current == "\u{EB3}" { return true }
        if extends(current) || (current.properties.isAlphabetic && linksForward(text[..<index])) { return false }
        return String.Index(index, within: text) != nil
    }

    private static func extends(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return scalar == "\u{200C}" || scalar == "\u{200D}" || (0x1F3FB...0x1F3FF).contains(scalar.value) || (0xE0020...0xE007F).contains(scalar.value)
        }
    }

    private static func linksForward(_ text: Substring) -> Bool {
        let tail = text.unicodeScalars.suffix(2)
        guard tail.count == 2, let link = tail.last, let base = tail.first, !link.isASCII, base.properties.isAlphabetic else { return false }
        return link == "\u{200D}" || link.properties.canonicalCombiningClass == .virama
    }
}
