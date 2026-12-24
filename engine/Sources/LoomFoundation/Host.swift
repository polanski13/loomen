@_extern(wasm, module: "loom", name: "put")
private func put(_ byte: Int32)

@_extern(wasm, module: "loom", name: "text")
private func text(_ kind: Int32, _ value: Double) -> Int32

@_extern(wasm, module: "loom", name: "byte")
private func byte(_ index: Int32) -> Int32

@_extern(wasm, module: "loom", name: "file")
private func file() -> Int32

@_extern(wasm, module: "loom", name: "word")
private func word(_ index: Int32) -> Int32

@_extern(wasm, module: "loom", name: "offset")
private func offset(_ seconds: Double) -> Double

@_extern(wasm, module: "loom", name: "clock")
private func clock(_ kind: Int32) -> Double

enum Host {
    enum Kind: Int32 { case locale, zone, date, template, number, symbols, name, relative, units, matches, log, order }

    static func text(_ kind: Kind, locale: String = "", zone: String = "", detail: String = "", value: Double = 0) -> String? {
        send(locale, zone, detail)
        let length = LoomFoundation.text(kind.rawValue, value)
        guard length >= 0 else { return nil }
        return String(decoding: (0..<length).map { UInt8(truncatingIfNeeded: byte($0)) }, as: UTF8.self)
    }

    static func fileSize(_ path: String) -> Int? {
        send(path)
        let size = LoomFoundation.file()
        return size >= 0 ? Int(size) : nil
    }

    static func file(_ path: String) -> [UInt8]? {
        guard let size = fileSize(path) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size + 3)
        for index in 0..<(Int32(size) + 3) / 4 {
            let word = word(index)
            bytes.append(UInt8(truncatingIfNeeded: word))
            bytes.append(UInt8(truncatingIfNeeded: word >> 8))
            bytes.append(UInt8(truncatingIfNeeded: word >> 16))
            bytes.append(UInt8(truncatingIfNeeded: word >> 24))
        }
        bytes.removeLast(bytes.count - size)
        return bytes
    }

    static func zoneOffset(_ zone: String, at seconds: Double) -> Int? {
        send(zone)
        let offset = offset(seconds)
        return offset.isFinite ? Int(offset) : nil
    }

    static var now: Double { clock(0) }
    static var uptime: Double { clock(1) }

    private static func send(_ parts: String...) {
        for part in parts {
            for unit in part.utf8 { put(Int32(unit)) }
            put(-1)
        }
    }
}
