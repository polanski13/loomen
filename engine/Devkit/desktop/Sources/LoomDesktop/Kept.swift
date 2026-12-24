import CLoomHost
import Foundation
import LoomCore

#if os(WASI) && !LOOM_RECORD
final class Kept {
    private enum Step: UInt32 {
        case lift, lower, lay, drop
    }

    private let id: UInt32
    private let x: Double, y: Double, alpha: Double, look: Look, epoch: Int

    private init(_ id: UInt32, _ look: Look, _ c: Canvas, _ epoch: Int) {
        (self.id, x, y, alpha, self.look, self.epoch) = (id, c.t.tx, c.t.ty, c.alpha, Self.placeless(look), epoch)
    }

    deinit { loom_web_keep(Step.drop.rawValue, id, 0, 0) }

    private static func placeless(_ look: Look) -> Look {
        var look = look
        (look.frame.x, look.frame.y) = (0, 0)
        return look
    }

    static func takes(_ c: Canvas) -> Bool { c.t.a == 1 && c.t.b == 0 && c.t.c == 0 && c.t.d == 1 && c.clip?.radii.isZero ?? true }

    static func suits(_ e: Element, but lens: Element?) -> Bool {
        if e.style.hidden { return true }
        if e === lens || e.kind.isScroll || e.kind == .segments || e.kind == .textField || e.kind == .searchField || e.style.backdrop != .null { return false }
        if (e.renderObject as? Shown)?.hosts == true { return false }
        return e.children.allSatisfy { suits($0, but: lens) }
    }

    static func record(_ look: Look, _ c: Canvas, _ epoch: Int, _ body: (Canvas) -> Bool) -> Kept? {
        loom_web_keep(Step.lift.rawValue, 0, 0, 0)
        let calm = body(c), id = loom_web_keep(Step.lower.rawValue, 0, 0, 0), made = Kept(id.magnitude, look, c, epoch)
        made.lay(c)
        return calm && id > 0 ? made : nil
    }

    func serves(_ look: Look, _ c: Canvas, _ epoch: Int) -> Bool { self.epoch == epoch && alpha == c.alpha && self.look == Self.placeless(look) }

    func lay(_ c: Canvas) { loom_web_keep(Step.lay.rawValue, id, Float(c.t.tx - x), Float(c.t.ty - y)) }
}
#endif

extension Element {
    func touch() {
        var next: Element? = self
        while let e = next {
            e.touched = true
            next = e.parent
        }
    }

    func quiet() {
        guard touched else { return }
        touched = false
        (renderObject as? Shown)?.forget()
        for child in children { child.quiet() }
    }

    func settle() -> CGRect {
        touched = false
        let inner = children.reduce(CGRect.null) { $0.union($1.settle()) }
        return kind.isTransparent ? inner : Painter.pose(self).bounds(CGRect(origin: .zero, size: frame.size).union(inner))
    }
}
