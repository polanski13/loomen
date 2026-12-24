import Foundation
import LoomCore

#if LOOM_PLAYER
enum Compiled {
    static func document(_ file: URL, prelude: Prelude) throws -> Document { try Document(data: Data(contentsOf: file.appendingPathExtension("bin")), limits: .bundled) }
    static func vector(_ file: URL) throws -> LoomVector { try LoomVector.decode([UInt8](Data(contentsOf: file.appendingPathExtension("bin")))) }

    static func path(_ data: String) -> LoomVector? {
        var sink = PathSink(), node = VectorNode()
        _ = sink.parse(data, maxPoints: VectorLimits.app.maxPoints * 2)
        node.verbCount = Int32(sink.verbs.count)
        var content = VectorContent()
        (content.width, content.height, content.viewBox) = (100, 100, [0, 0, 100, 100])
        (content.points, content.verbs, content.nodes) = (sink.points, sink.verbs, [node])
        return LoomVector(content)
    }
}
#else
import LoomCompiler

enum Compiled {
    static func document(_ file: URL, prelude: Prelude) throws -> Document {
        let source = try String(contentsOf: file, encoding: .utf8), folder = file.deletingLastPathComponent()
        do {
            return try LoomCompiler.compile(source, prelude: prelude.text.isEmpty ? nil : prelude.text, libraries: prelude.libraries,
                                            resources: LoomSVG.fileResolver(base: folder), modules: LoomScreenBuild.moduleFiles(root: folder), sourceID: file.path)
        } catch let error as CompileError {
            throw Failure("\(error.file ?? file.path):\(error.line):\(error.column): \(error.message)")
        }
    }

    static func vector(_ file: URL) throws -> LoomVector { try LoomSVG.compile(String(contentsOf: file, encoding: .utf8)).vector }

    static func path(_ data: String) -> LoomVector? {
        let clean = data.filter { $0 != "\"" && $0 != "<" && $0 != "&" }
        return try? LoomSVG.compile("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\" viewBox=\"0 0 100 100\"><path d=\"\(clean)\"/></svg>").vector
    }
}
#endif
