import Foundation
import LoomCore

struct Table {
    private let bytes: [UInt8]
    private let count: Int

    init(_ bytes: [UInt8]) throws {
        guard bytes.count >= 4 else { throw Failure("a table is too short") }
        self.bytes = bytes
        count = Self.word(bytes, 0)
        guard count <= (bytes.count - 4) / 8 else { throw Failure("a table is cut") }
        var last = 4 + count * 8
        for at in 0..<count * 2 {
            let mark = Self.word(bytes, 4 + at * 4)
            guard mark >= last, mark <= bytes.count else { throw Failure("a table is broken at \(at / 2)") }
            last = mark
        }
    }

    init?(beside file: URL) throws {
        let made = file.appendingPathExtension("table")
        guard FileManager.default.fileExists(atPath: made.path) else { return nil }
        try self.init([UInt8](Data(contentsOf: made)))
    }

    private static func word(_ bytes: [UInt8], _ at: Int) -> Int {
        Int(truncatingIfNeeded: UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3] & 0x7f) << 24)
    }

    private func mark(_ at: Int) -> Int { at < count * 2 ? Self.word(bytes, 4 + at * 4) : bytes.count }

    func bytes(_ key: String) -> ArraySlice<UInt8>? {
        var key = key
        return key.withUTF8 { wanted in
            var low = 0, high = count
            while low < high {
                let middle = (low + high) / 2, from = mark(middle * 2), to = mark(middle * 2 + 1), shared = min(to - from, wanted.count)
                var at = 0
                while at < shared, bytes[from + at] == wanted[at] { at += 1 }
                if at == shared, to - from == wanted.count { return bytes[to..<mark(middle * 2 + 2)] }
                if at < shared ? bytes[from + at] < wanted[at] : to - from < wanted.count { low = middle + 1 } else { high = middle }
            }
            return nil
        }
    }

    subscript(key: String) -> String? { bytes(key).map { String(decoding: $0, as: UTF8.self) } }

    static func parts(_ bytes: ArraySlice<UInt8>, _ mark: UInt8) -> [ArraySlice<UInt8>] { bytes.split(separator: mark, omittingEmptySubsequences: false) }
    static func text(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }
    static func filled(_ bytes: ArraySlice<UInt8>) -> String? { bytes.isEmpty ? nil : text(bytes) }
}

struct Index<Kept> {
    private var known: [String: Kept]
    private let table: Table?
    private let make: (ArraySlice<UInt8>) -> Kept?

    init(_ known: [String: Kept] = [:]) { (self.known, table, make) = (known, nil, { _ in nil }) }
    init(_ table: Table, _ make: @escaping (ArraySlice<UInt8>) -> Kept?) { (known, self.table, self.make) = ([:], table, make) }

    subscript(name: String) -> Kept? {
        get { known[name] ?? table?.bytes(name).flatMap(make) }
        set { known[name] = newValue }
    }

    func family(_ name: String) -> Kept? {
        guard table == nil else {
            var stem = Substring(name)
            while true {
                if let made = self[stem + "*"] { return made }
                guard !stem.isEmpty else { return nil }
                stem.removeLast()
            }
        }
        return known.filter { $0.key.hasSuffix("*") && name.hasPrefix($0.key.dropLast()) }.max { $0.key.count < $1.key.count }?.value
    }
}
