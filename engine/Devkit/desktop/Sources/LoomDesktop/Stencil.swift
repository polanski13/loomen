import CLoomHost
import Foundation
import LoomCore

enum Stencil {
    static func known(_ mask: Value) -> Bool {
        if case .null = mask { return false }
        guard let fields = mask.fields else { return mask.asString == "circle" || mask.asString == "capsule" }
        if let outline = fields["outline"], outline != .null { return false }
        return fields["path"]?.asString != nil
    }

    static func end(_ name: String?) -> UInt32 { name == "round" ? 1 : name == "square" || name == "bevel" ? 2 : 0 }

    static func plain(_ e: Element) -> Bool {
        let s = e.style
        guard e.kind == .rect, e.children.isEmpty, s.pathData.isEmpty, s.borderWidth == 0, s.shadow == 0 else { return false }
        return s.gradient == .null && s.shadowStyle == .null && s.backdrop == .null
    }
}

extension Painter {
    @discardableResult
    func stencil(_ mask: Value, _ c: Canvas, _ ink: Ink, _ bounds: CGRect, within: Bool) -> Bool {
        guard let fields = mask.fields else {
            let side = min(bounds.width, bounds.height), wide = mask.asString == "capsule"
            c.fill(wide ? bounds : bounds.insetBy(dx: (bounds.width - side) / 2, dy: (bounds.height - side) / 2), Radii(Double(side) / 2), ink)
            return true
        }
        guard let content = images.path(fields["path"]?.asString ?? "")?.content, let node = content.nodes.first(where: { !$0.group && $0.verbCount > 0 }) else { return true }
        let width = fields["stroke"]?.asDouble ?? 0
        if within { guard width <= 0, let box = content.box(node), bounds.insetBy(dx: -0.01, dy: -0.01).contains(box) else { return false } }
        loom_path_begin()
        if width > 0 {
            c.outline(content, node)
            loom_path_stroke(ink.faded(c.alpha).packed, Float(width * c.t.magnitude), Stencil.end(fields["cap"]?.asString), Stencil.end(fields["join"]?.asString))
        } else {
            c.trace(content, node)
            loom_path_fill(ink.faded(c.alpha).packed, fields["fillRule"]?.asString == "evenOdd")
        }
        return true
    }
}
