import CLoomHost
import Foundation
import LoomCore

extension Screen {
    enum Touch: UInt32 { case ask, hold, abandon, begin, move, end, settle }

    struct Claim: OptionSet {
        let rawValue: UInt32
        static let grabs = Claim(rawValue: 1), vertical = Claim(rawValue: 2), horizontal = Claim(rawValue: 4)
        static let free = Claim(rawValue: 8), waits = Claim(rawValue: 16)
    }

    func touch(_ kind: Touch, _ p: CGPoint, dx: Double = 0, dy: Double = 0) -> UInt32 {
        touching = true
        switch kind {
        case .ask: return claim(p).rawValue
        case .hold: return hold(p) ? 1 : 0
        case .abandon: abandon()
        case .begin: grip(p, true)
        case .move: return scroll(p, dx: dx, dy: dy, precise: true) ? 1 : 0
        case .end: return grip(p, false) ? 1 : 0
        case .settle: exit()
        }
        return 0
    }

    func claim(_ p: CGPoint) -> Claim {
        var claim = child(p).map { $0.claim($0.local(p)) } ?? touched(p)
        for e in trail(p).map(\.element) {
            if e.style.onScroll != nil, !e.style.disabled { claim.formUnion([.vertical, .horizontal, .free]) }
            if e.kind == .scroll, e.maxScrollOffset > 0 { claim.insert(.vertical) }
            if e.kind == .hscroll, e.contentSize.width > e.frame.width { claim.insert(.horizontal) }
        }
        return claim
    }

    private func touched(_ p: CGPoint) -> Claim {
        if painter.tabs?.covers(p) == true { return .grabs }
        guard let e = hit(p, Self.interactive)?.element else { return [] }
        if e.kind == .slider || e.kind == .stepSlider || e.style.onPress != nil && e.style.hoverPoint { return .grabs }
        return Field.takes(e) || e.style.tapOnPress ? .waits : []
    }

    private func hold(_ p: CGPoint) -> Bool {
        if let child = child(p) { return child.hold(child.local(p)) }
        guard hit(p, { $0.style.onMenu != nil }) != nil, painter.pressed?.style.onLongPress == nil else { return false }
        abandon()
        menu(p)
        return true
    }

    @discardableResult
    private func grip(_ p: CGPoint, _ held: Bool) -> Bool {
        if let child = child(p), child.rolls(child.local(p)) { return child.grip(child.local(p), held) }
        let still = !painter.stretch.active(at: clock.now)
        if held { painter.stretch.grip(at: clock.now) } else { painter.stretch.release(at: clock.now) }
        loom_host_redraw()
        return still
    }
}
