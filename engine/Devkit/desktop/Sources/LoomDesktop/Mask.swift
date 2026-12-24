import CLoomHost
import Foundation
import LoomCore

extension Painter {
    static func mask(_ e: Element) -> Element? {
        guard !e.children.isEmpty, e.style.mask != .null, e.style.mask.asString == "content" else { return nil }
        return e.children.first { $0.style.maskContent && !$0.style.hidden }
    }
}

extension Canvas {
    func masked(_ area: CGRect, _ content: (Canvas) -> Void, by mask: (Canvas) -> Void) {
        #if os(WASI) && !LOOM_RECORD
        guard area.width > 0, area.height > 0 else { return }
        loom_web_layer(0, Float(area.minX), Float(area.minY), Float(area.width), Float(area.height))
        content(self)
        loom_web_layer(1, 0, 0, 0, 0)
        var bare = self
        bare.alpha = 1
        bare.clip = nil
        mask(bare)
        loom_web_layer(2, 0, 0, 0, 0)
        #else
        content(self)
        #endif
    }
}
