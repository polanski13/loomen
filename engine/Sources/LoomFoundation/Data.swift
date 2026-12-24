public struct Data: RandomAccessCollection, MutableCollection, RangeReplaceableCollection, Hashable, Sendable {
    public typealias Element = UInt8
    public typealias Index = Int
    public typealias SubSequence = Data

    private var storage: ArraySlice<UInt8>

    public init() { storage = [] }
    public init(capacity: Int) {
        storage = []
        storage.reserveCapacity(capacity)
    }
    public init(count: Int) { storage = ArraySlice(repeating: 0, count: count) }
    public init<Bytes: Sequence>(_ bytes: Bytes) where Bytes.Element == UInt8 { storage = ArraySlice(bytes) }
    private init(slice: ArraySlice<UInt8>) { storage = slice }

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public var count: Int {
        get { storage.count }
        set {
            if newValue > count { storage.append(contentsOf: repeatElement(0, count: newValue - count)) } else { storage.removeLast(count - newValue) }
        }
    }

    public var span: Span<UInt8> { @_lifetime(borrow self) borrowing get { storage.span } }
    public var mutableSpan: MutableSpan<UInt8> { @_lifetime(&self) mutating get { storage.mutableSpan } }

    public subscript(position: Int) -> UInt8 {
        get { storage[position] }
        set { storage[position] = newValue }
    }

    public subscript(bounds: Range<Int>) -> Data {
        get { Data(slice: storage[bounds]) }
        set { storage[bounds] = newValue.storage }
    }

    public mutating func replaceSubrange<Bytes: Collection>(_ range: Range<Int>, with bytes: Bytes) where Bytes.Element == UInt8 {
        storage.replaceSubrange(range, with: bytes)
    }

    public mutating func reserveCapacity(_ capacity: Int) { storage.reserveCapacity(capacity) }
    public mutating func append(_ byte: UInt8) { storage.append(byte) }
    public mutating func append(_ other: Data) { storage.append(contentsOf: other.storage) }
    public mutating func append<Bytes: Sequence>(contentsOf bytes: Bytes) where Bytes.Element == UInt8 { storage.append(contentsOf: bytes) }

    public static func == (left: Data, right: Data) -> Bool { left.storage == right.storage }
    public func hash(into hasher: inout Hasher) { hasher.combine(storage) }
}

extension Data {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    private static let digits: [UInt8] = {
        var table = [UInt8](repeating: 255, count: 256)
        for (value, letter) in alphabet.enumerated() { table[Int(letter)] = UInt8(value) }
        return table
    }()

    public func base64EncodedString() -> String {
        var output: [UInt8] = []
        output.reserveCapacity((count + 2) / 3 * 4)
        var index = startIndex
        while index < endIndex {
            let left = endIndex - index
            let group = UInt32(self[index]) << 16 | (left > 1 ? UInt32(self[index + 1]) << 8 : 0) | (left > 2 ? UInt32(self[index + 2]) : 0)
            output.append(Self.alphabet[Int(group >> 18)])
            output.append(Self.alphabet[Int(group >> 12 & 63)])
            output.append(left > 1 ? Self.alphabet[Int(group >> 6 & 63)] : 61)
            output.append(left > 2 ? Self.alphabet[Int(group & 63)] : 61)
            index += 3
        }
        return String(decoding: output, as: UTF8.self)
    }

    public init?(base64Encoded text: String) {
        let source = Array(text.utf8)
        guard source.count.isMultiple(of: 4) else { return nil }
        self.init(capacity: source.count / 4 * 3)
        for start in stride(from: 0, to: source.count, by: 4) {
            let last = start + 4 == source.count
            let padding = last ? (source[start + 3] == 61 ? (source[start + 2] == 61 ? 2 : 1) : 0) : 0
            var group: UInt32 = 0
            for offset in 0..<4 {
                let digit = offset >= 4 - padding ? 0 : Self.digits[Int(source[start + offset])]
                guard digit < 64 else { return nil }
                group = group << 6 | UInt32(digit)
            }
            append(UInt8(group >> 16))
            if padding < 2 { append(UInt8(group >> 8 & 255)) }
            if padding < 1 { append(UInt8(group & 255)) }
        }
    }
}
