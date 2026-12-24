#if LOOM_PLAYER
import LoomCore
import LoomGeometry

typealias CGAffineTransform = LoomTransform

extension Document {
    static var openingMetaHandler: String { "openingMeta" }
}

enum LoomDocs {
    static func unavailable(_: String) -> String? { nil }
}
#endif
