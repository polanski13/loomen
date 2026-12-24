public final class NSNull: NSObject {}

public enum JSONSerialization {
    public struct WritingOptions: OptionSet, Sendable {
        public static let sortedKeys = WritingOptions(rawValue: 2)

        public let rawValue: UInt

        public init(rawValue: UInt) { self.rawValue = rawValue }
    }

    public struct Failure: Error {}

    public static func data(withJSONObject object: Any, options: WritingOptions = []) throws -> Data {
        var output: [UInt8] = []
        try write(object, to: &output)
        return Data(output)
    }

    private static func write(_ object: Any, to output: inout [UInt8]) throws {
        switch object {
        case let text as String: write(text, to: &output)
        case let flag as Bool: output += Array((flag ? "true" : "false").utf8)
        case let number as Int: output += Array(String(number).utf8)
        case let number as Double:
            guard number.isFinite else { throw Failure() }
            output += Array(Digits.shortened(number).utf8)
        case is NSNull: output += Array("null".utf8)
        case let items as [Any]:
            output.append(UInt8(ascii: "["))
            for (index, item) in items.enumerated() {
                if index > 0 { output.append(UInt8(ascii: ",")) }
                try write(item, to: &output)
            }
            output.append(UInt8(ascii: "]"))
        case let record as [String: Any]:
            output.append(UInt8(ascii: "{"))
            for (index, entry) in record.sorted(by: { KeyOrder.precedes($0.key, $1.key) }).enumerated() {
                if index > 0 { output.append(UInt8(ascii: ",")) }
                write(entry.key, to: &output)
                output.append(UInt8(ascii: ":"))
                try write(entry.value, to: &output)
            }
            output.append(UInt8(ascii: "}"))
        default: throw Failure()
        }
    }

    private static func write(_ text: String, to output: inout [UInt8]) {
        output.append(UInt8(ascii: "\""))
        for byte in text.utf8 {
            switch byte {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): output += [UInt8(ascii: "\\"), byte]
            case 8: output += Array("\\b".utf8)
            case 9: output += Array("\\t".utf8)
            case 10: output += Array("\\n".utf8)
            case 12: output += Array("\\f".utf8)
            case 13: output += Array("\\r".utf8)
            case 0..<32: output += Array(("\\u00" + (byte < 16 ? "0" : "") + String(byte, radix: 16)).utf8)
            default: output.append(byte)
            }
        }
        output.append(UInt8(ascii: "\""))
    }
}
