import Foundation
import LoomCompiler
import LoomCore

enum Compiler {
    private(set) static var answer: [UInt8] = []

    static func run() -> Int32 {
        do {
            let source = try String(contentsOf: URL(fileURLWithPath: "/source.loom"), encoding: .utf8)
            answer = [UInt8](try LoomCompiler.compile(source, sourceID: "/source.loom").encoded())
            return Int32(answer.count)
        } catch {
            answer = Array(text(error).utf8)
            return -Int32(answer.count)
        }
    }

    static func word(_ index: Int) -> Int32 {
        var word: UInt32 = 0
        for place in 0..<4 where answer.indices.contains(index * 4 + place) { word |= UInt32(answer[index * 4 + place]) << (place * 8) }
        return Int32(bitPattern: word)
    }

    private static func text(_ error: Error) -> String {
        guard let error = error as? CompileError else { return "1:1:" + ((error as? any CustomStringConvertible)?.description ?? "the screen could not be read") }
        return String(error.line) + ":" + String(error.column) + ":" + error.message
    }
}

@_expose(wasm, "loom_compile")
@_cdecl("loom_compile")
public func compile() -> Int32 { Compiler.run() }

@_expose(wasm, "loom_compiled")
@_cdecl("loom_compiled")
public func compiled(_ index: Int32) -> Int32 { Compiler.word(Int(index)) }
