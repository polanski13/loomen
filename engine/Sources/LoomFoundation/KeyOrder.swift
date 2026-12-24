enum KeyOrder {
    private static let symbols = Array("\t\n\u{0b}\u{0c}\r _-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$".utf8)
    private static let weights: [UInt8] = (0..<128).map { byte in
        switch UInt8(byte) {
        case let letter where 97...122 ~= letter: return letter - 97 + 80
        case let letter where 65...90 ~= letter: return letter - 65 + 80
        case let digit where 48...57 ~= digit: return digit - 48 + 60
        case let other: return symbols.firstIndex(of: other).map { UInt8($0 + 1) } ?? 0
        }
    }

    static func precedes(_ left: String, _ right: String) -> Bool {
        let first = Array(left.utf8), second = Array(right.utf8)
        guard first.allSatisfy({ $0 < 128 }), second.allSatisfy({ $0 < 128 }) else {
            let answer = Host.text(.order, locale: left, zone: right)
            return answer == "0" ? left < right : answer == "-1"
        }
        let one = keys(first), two = keys(second)
        if one != two { return one.lexicographicallyPrecedes(two) }
        for (a, b) in zip(first, second) where a != b { return a > b }
        return first.count < second.count
    }

    private static func keys(_ text: [UInt8]) -> [UInt8] {
        var output: [UInt8] = [], index = 0
        while index < text.count {
            guard 48...57 ~= text[index] else {
                if weights[Int(text[index])] > 0 { output.append(weights[Int(text[index])]) }
                index += 1
                continue
            }
            let run = text[index...].prefix { 48...57 ~= $0 }, digits = run.drop { $0 == 48 }
            output.append(60)
            output.append(UInt8(clamping: digits.count))
            output += digits
            index += run.count
        }
        return output
    }
}
