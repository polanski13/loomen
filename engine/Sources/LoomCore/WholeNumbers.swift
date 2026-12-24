public enum LoomWholeNumbers {
    public static let limit: Double = Int.bitWidth == 64 ? 9.2e18 : 2_147_483_648
    static let unitFractions: Double = 9_007_199_254_740_992
    static let plainText: Double = Int.bitWidth == 64 ? 1e15 : unitFractions

    @inline(__always)
    public static func value(_ number: Int64) -> Value {
        Int(exactly: number).map(Value.int) ?? .double(Double(number))
    }

    @inline(__always)
    public static func index(_ number: UInt32) -> Int { Int(exactly: number) ?? .max }

    static func truncated(_ value: Value) -> Int64? {
        switch value {
        case let .double(number): return number.magnitude < 9.2e18 ? Int64(number) : nil
        case let .string(text): return Int64(text)
        default: return value.asInt.map(Int64.init)
        }
    }

    @inline(__always)
    static func packed(_ value: Value) -> Int64? {
        switch value {
        case let .int(number): return Int64(number)
        case let .double(number) where Int.bitWidth < 64 && number.magnitude < unitFractions: return Int64(exactly: number)
        default: return nil
        }
    }
}
