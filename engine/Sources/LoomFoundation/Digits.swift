public protocol FormatArgument {}

extension Int: FormatArgument {}
extension Double: FormatArgument {}
extension String: FormatArgument {}

enum Digits {
    static func padded(_ number: Int, _ width: Int) -> String {
        let text = String(number.magnitude)
        return (number < 0 ? "-" : "") + String(repeating: "0", count: max(0, width - text.utf8.count)) + text
    }

    static func fixed(_ number: Double, _ places: Int) -> String {
        guard number.isFinite else { return number.isNaN ? "nan" : number < 0 ? "-inf" : "inf" }
        let sign = number.sign == .minus ? "-" : ""
        let exponent = number == 0 ? 0 : Int(number.exponent) - 52
        var limbs = number == 0 ? [0] : words(UInt64(number.significand * 0x1p52))
        for _ in 0..<places { limbs = multiplied(limbs, by: 10, adding: 0) }
        limbs = exponent >= 0 ? shiftedLeft(limbs, exponent) : roundedRight(limbs, -exponent)
        let text = decimal(limbs)
        guard places > 0 else { return sign + text }
        let whole = String(repeating: "0", count: max(0, places + 1 - text.utf8.count)) + text
        return sign + whole.dropLast(places) + "." + whole.suffix(places)
    }

    static func shortened(_ number: Double) -> String {
        guard number != 0 else { return number.sign == .minus ? "-0" : "0" }
        var power = Int(log10(number.magnitude).rounded(.down))
        var digits = significant(number.magnitude, power)
        if digits.count > 17 { power += 1 } else if digits.count < 17 { power -= 1 }
        if digits.count != 17 { digits = significant(number.magnitude, power) }
        let kept = max(1, (digits.lastIndex { $0 != 48 } ?? 0) + 1), sign = number < 0 ? "-" : ""
        let text = { (range: Range<Int>) in String(decoding: digits[range], as: UTF8.self) }
        guard (-4..<17).contains(power) else {
            return sign + text(0..<1) + (kept > 1 ? "." + text(1..<kept) : "") + (power < 0 ? "e-" : "e+") + padded(abs(power), 2)
        }
        guard power >= 0 else { return sign + "0." + String(repeating: "0", count: -power - 1) + text(0..<kept) }
        return sign + text(0..<power + 1) + (kept > power + 1 ? "." + text(power + 1..<kept) : "")
    }

    private static func significant(_ number: Double, _ power: Int) -> [UInt8] {
        guard power > 16 else { return Array(fixed(number, 16 - power).utf8).filter { $0 != 46 }.trimmed }
        let whole = Array(fixed(number, 0).utf8), rest = whole[(whole.count - power + 16)...]
        guard let first = rest.first, first > 53 || (first == 53 && (rest.dropFirst().contains { $0 != 48 } || whole[rest.startIndex - 1] % 2 == 1)) else { return Array(whole[..<rest.startIndex]) }
        var digits = Array(whole[..<rest.startIndex]), index = digits.count - 1
        while index >= 0, digits[index] == 57 {
            digits[index] = 48
            index -= 1
        }
        if index < 0 { digits.insert(49, at: 0) } else { digits[index] += 1 }
        return digits
    }

    private static func words(_ value: UInt64) -> [UInt32] { [UInt32(truncatingIfNeeded: value), UInt32(value >> 32)] }

    private static func multiplied(_ limbs: [UInt32], by factor: UInt64, adding extra: UInt64) -> [UInt32] {
        var result = limbs, carry = extra
        for index in result.indices {
            let product = UInt64(result[index]) * factor + carry
            result[index] = UInt32(truncatingIfNeeded: product)
            carry = product >> 32
        }
        if carry > 0 { result.append(UInt32(carry)) }
        return result
    }

    private static func shiftedLeft(_ limbs: [UInt32], _ count: Int) -> [UInt32] {
        [UInt32](repeating: 0, count: count / 32) + multiplied(limbs, by: 1 << UInt64(count % 32), adding: 0)
    }

    private static func roundedRight(_ limbs: [UInt32], _ count: Int) -> [UInt32] {
        let bit = { (index: Int) in index / 32 < limbs.count && limbs[index / 32] >> UInt32(index % 32) & 1 == 1 }
        let half = bit(count - 1), below = (0..<(count - 1)).contains { bit($0) }, skip = count / 32, shift = UInt32(count % 32)
        var result = limbs.indices.dropFirst(skip).map { index -> UInt32 in
            shift == 0 ? limbs[index] : limbs[index] >> shift | (index + 1 < limbs.count ? limbs[index + 1] << (32 - shift) : 0)
        }
        if result.isEmpty { result = [0] }
        return half && (below || result[0] & 1 == 1) ? multiplied(result, by: 1, adding: 1) : result
    }

    private static func decimal(_ limbs: [UInt32]) -> String {
        var rest = limbs, groups: [String] = []
        while let top = rest.last {
            guard top > 0 else {
                rest.removeLast()
                continue
            }
            var remainder: UInt64 = 0
            for index in rest.indices.reversed() {
                let current = remainder << 32 | UInt64(rest[index])
                rest[index] = UInt32(current / 1_000_000_000)
                remainder = current % 1_000_000_000
            }
            groups.append(String(remainder))
        }
        guard let first = groups.last else { return "0" }
        return groups.dropLast().reversed().reduce(first) { $0 + String(repeating: "0", count: 9 - $1.utf8.count) + $1 }
    }

    static func format(_ format: String, _ arguments: [FormatArgument]) -> String {
        var output = "", rest = arguments[...], source = Substring(format)
        while let mark = source.firstIndex(of: "%") {
            output += source[..<mark]
            source = source[source.index(after: mark)...]
            let head = source.prefix { $0 == "." || $0.isNumber }
            source = source.dropFirst(head.count)
            guard let kind = source.popFirst(), kind != "%" else {
                output += "%"
                continue
            }
            let sizes = head.split(separator: ".", omittingEmptySubsequences: false), zeros = head.hasPrefix("0")
            let width = sizes.first.flatMap { Int($0) } ?? 0, text: String
            switch (kind, rest.popFirst()) {
            case let ("f", number as Double): text = fixed(number, sizes.count > 1 ? Int(sizes[1]) ?? 0 : 6)
            case let ("f", number as Int): text = fixed(Double(number), sizes.count > 1 ? Int(sizes[1]) ?? 0 : 6)
            case let ("d", number as Int): text = String(number)
            case let ("x", number as Int): text = String(UInt(bitPattern: number), radix: 16)
            case let ("@", value as String): text = value
            default: preconditionFailure("unsupported format \(format)")
            }
            output += String(repeating: zeros ? "0" : " ", count: max(0, width - text.count)) + text
        }
        return output + source
    }
}

extension String {
    public init(format: String, _ arguments: FormatArgument...) { self = Digits.format(format, arguments) }
}

extension [UInt8] {
    fileprivate var trimmed: [UInt8] { Array(drop { $0 == 48 }) }
}
