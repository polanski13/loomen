import Foundation

enum LoomCompilerResources {
    #if LOOM_PLAYER
    static func url(_ name: String, withExtension type: String, subdirectory: String) -> URL? { URL(fileURLWithPath: "/\(subdirectory)/\(name).\(type)") }
    #else
    static let bundle: Bundle = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("Loom_LoomCompiler.bundle")) } ?? Bundle.module

    static func url(_ name: String, withExtension type: String, subdirectory: String) -> URL? {
        #if os(WASI)
        return bundle.resourceURL?.appendingPathComponent("\(subdirectory)/\(name).\(type)")
        #else
        return bundle.url(forResource: name, withExtension: type, subdirectory: subdirectory)
        #endif
    }
    #endif
}
