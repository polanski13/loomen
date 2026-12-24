import Foundation
import LoomCore

final class Tabs {
    struct Pill: Equatable {
        var rect = CGRect.zero
        var lift = 0.0

        func mixed(_ other: Pill, _ amount: Double) -> Pill {
            func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(amount) }
            let a = rect, b = other.rect
            return Pill(rect: CGRect(x: between(a.minX, b.minX), y: between(a.minY, b.minY), width: between(a.width, b.width), height: between(a.height, b.height)),
                        lift: lift + (other.lift - lift) * amount)
        }
    }

    private struct Hold {
        let start: CGPoint
        let center: CGFloat
        var position: CGFloat
        var dragging = false
    }

    static let duration = 0.4
    static let slack: CGFloat = 3
    static let raise = CGSize(width: 10, height: 8)

    private let id: String
    private let slot: String
    private(set) weak var group: Element?
    private var origin = CGPoint.zero
    private(set) var frames: [CGRect] = []
    private(set) var selected = 0
    private var preview = -1
    private var hold: Hold?
    private var from = Pill(), to = Pill(), began = -Double.infinity

    init?(_ document: Document) {
        guard let id = document.meta["tabGroup"]?.asString, !id.isEmpty else { return nil }
        self.id = id
        slot = document.meta["tabGroupState"]?.asString ?? "tabGroup"
    }

    static func settled(_ passed: Double) -> Double {
        guard passed > 0 else { return 0 }
        guard passed < duration else { return 1 }
        let turn = (1000.0 / 3).squareRoot() * passed * 0.5 / duration
        return 1 - (1 + turn) * exp(-turn)
    }

    func pill(at time: Double) -> Pill { from.mixed(to, Self.settled(time - began)) }

    func moving(at time: Double) -> Bool { time - began < Self.duration }

    func position(at x: CGFloat) -> CGFloat {
        guard frames.count > 1 else { return 0 }
        for index in 0..<(frames.count - 1) where x < frames[index + 1].midX {
            return CGFloat(index) + min(1, max(0, (x - frames[index].midX) / max(1, frames[index + 1].midX - frames[index].midX)))
        }
        return CGFloat(frames.count - 1)
    }

    private func target() -> Pill {
        guard !frames.isEmpty else { return Pill() }
        let position = min(CGFloat(frames.count - 1), max(0, hold?.position ?? CGFloat(selected)))
        let lower = Int(position), upper = min(lower + 1, frames.count - 1)
        let rest = Pill(rect: frames[lower]).mixed(Pill(rect: frames[upper]), Double(position) - Double(lower)).rect
        return hold == nil ? Pill(rect: rest) : Pill(rect: rest.insetBy(dx: -Self.raise.width, dy: -Self.raise.height), lift: 1)
    }

    private func settle(at time: Double, animated: Bool) {
        let next = target()
        guard next != to else { return }
        from = animated ? pill(at: time) : next
        to = next
        began = animated ? time : -.infinity
    }

    func sync(_ runtime: LoomRuntime, at time: Double, place: (Element) -> CGPoint) {
        var found: Element?, items: [Element] = []
        let prefix = id + ".item."
        runtime.root.forEachDescendant { e in
            if found == nil, e.style.id == self.id { found = e }
            if e.style.id.hasPrefix(prefix) { items.append(e) }
        }
        guard let found, !found.style.hidden else {
            (group, frames, hold) = (nil, [], nil)
            return
        }
        let corner = place(found), next = items.map { CGRect(origin: place($0), size: $0.frame.size).offsetBy(dx: -corner.x, dy: -corner.y) }
        let fresh = group == nil || next != frames, state = runtime.value(of: slot)?.fields
        (group, origin, frames) = (found, corner, next)
        if fresh { hold = nil }
        selected = max(0, min(frames.count - 1, state?["selected"]?.asInt ?? 0))
        settle(at: time, animated: !fresh)
    }

    private func announce(_ runtime: LoomRuntime, animated: Bool) {
        let next = hold.map { Int($0.position.rounded()) } ?? -1
        guard next != preview else { return }
        preview = next
        _ = runtime.handle("tabPreview", [.int(next), .bool(animated)])
    }

    func holds(_ e: Element) -> Bool { group != nil && e.style.id.hasPrefix(id + ".item.") }

    func covers(_ p: CGPoint) -> Bool { group.map { CGRect(origin: origin, size: $0.frame.size).contains(p) } ?? false }

    func down(_ p: CGPoint, _ runtime: LoomRuntime, at time: Double) -> Bool {
        guard let group else { return false }
        let local = CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        guard CGRect(origin: .zero, size: group.frame.size).contains(local),
              let index = frames.indices.min(by: { abs(frames[$0].midX - local.x) < abs(frames[$1].midX - local.x) }) else { return false }
        hold = Hold(start: local, center: frames[index].midX, position: CGFloat(index))
        settle(at: time, animated: true)
        announce(runtime, animated: true)
        return true
    }

    func move(_ p: CGPoint, _ runtime: LoomRuntime, at time: Double) -> Bool {
        guard var held = hold else { return false }
        let shift = p.x - origin.x - held.start.x
        guard held.dragging || abs(shift) >= Self.slack else { return true }
        held.dragging = true
        held.position = position(at: held.center + shift)
        hold = held
        if moving(at: time) { to = target() } else { settle(at: time, animated: false) }
        announce(runtime, animated: false)
        return true
    }

    func up(_ p: CGPoint, _ runtime: LoomRuntime, at time: Double) -> Bool {
        guard move(p, runtime, at: time), let held = hold else { return false }
        let index = Int(held.position.rounded())
        hold = nil
        if index == selected {
            settle(at: time, animated: true)
            _ = runtime.handle("tabRepeat", [.int(index)])
        } else {
            selected = index
            settle(at: time, animated: true)
            _ = runtime.handle("tabSelect", [.int(index), .bool(held.dragging)])
        }
        announce(runtime, animated: true)
        return true
    }

    func cancel(at time: Double) {
        guard hold != nil else { return }
        (hold, preview) = (nil, -1)
        settle(at: time, animated: true)
    }

    func draw(_ c: Canvas, _ palette: Palette, at time: Double) {
        let pill = pill(at: time), text = palette.ink(.token("text"), "text"), radii = Radii(Double(pill.rect.height) / 2)
        c.fill(pill.rect, radii, text.opaque(palette.isDark ? 0.12 : 0.08))
        guard pill.lift > 0 else { return }
        c.fill(pill.rect, radii, palette.ink(.token("card"), "card").opaque(0.85 * pill.lift), border: 0.5, borderInk: text.opaque(0.1 * pill.lift))
    }
}
