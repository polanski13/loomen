import Foundation
import LoomCore

extension Screen {
    func claims(_ p: CGPoint) -> Bool { opaque || hit(p) { stops($0, p) } != nil }

    private func stops(_ e: Element, _ p: CGPoint) -> Bool {
        let s = e.style
        guard s.opacity > 0 else { return false }
        var above: Element? = e
        while let now = above {
            if now.style.hitThrough, !(Self.interactive(e) && now.parent == nil) { return false }
            above = now.parent
        }
        if Self.interactive(e) || s.onScroll != nil || s.onMenu != nil || s.onHover != nil || e.kind.isScroll { return true }
        switch e.kind {
        case .media: return embeds(e, at: p)
        case .spacer: return false
        case .vstack, .hstack, .zstack, .list, .hlist, .grid, .wrap, .fits:
            return s.background != nil || s.borderWidth > 0 || s.shadow > 0 || s.backdrop != .null
        default: return true
        }
    }
}
