import Foundation
import LoomCore

struct Segments {
    static let height: CGFloat = 40, compactHeight: CGFloat = 30, lens: CGFloat = 3, inset: CGFloat = 16

    private var from = CGRect.zero
    private var to = CGRect.zero
    private var position: Double?
    private var began = -Double.infinity

    mutating func show(_ next: CGRect, position: Double, at time: Double, animated: Bool) -> CGRect {
        if self.position == nil || !animated || self.position == position && !live(at: time) {
            (from, to, began) = (next, next, -.infinity)
        } else if self.position != position {
            (from, to, began) = (rect(at: time), next, time)
        } else {
            to = next
        }
        self.position = position
        return rect(at: time)
    }

    func rect(at time: Double) -> CGRect { Tabs.Pill(rect: from).mixed(Tabs.Pill(rect: to), Tabs.settled(time - began)).rect }

    func live(at time: Double) -> Bool { time - began < Tabs.duration }

    static func widths(_ items: [Double], room: Double, allowance: Double) -> [Double] {
        let total = items.reduce(0, +)
        guard !items.isEmpty, total <= room + allowance else { return items }
        var exact = items
        if total > room {
            let less = (total - room) / Double(items.count)
            exact = items.map { $0 - less }
        } else {
            var rest = room, count = items.count, common = room
            for item in items.sorted(by: >) {
                common = rest / Double(count)
                if item <= common { break }
                rest -= item
                count -= 1
            }
            exact = items.map { max($0, common) }
        }
        var sum = 0.0, edge = 0.0
        return exact.indices.map { index in
            sum += exact[index]
            let next = index == exact.count - 1 ? room : sum.rounded()
            defer { edge = next }
            return next - edge
        }
    }

    static func frame(at position: Double, slots: [CGRect]) -> CGRect {
        guard let last = slots.indices.last else { return .zero }
        let place = min(max(position.isFinite ? position : 0, 0), Double(last)), lower = Int(place)
        return Tabs.Pill(rect: slots[lower]).mixed(Tabs.Pill(rect: slots[min(lower + 1, last)]), place - Double(lower)).rect
    }

    static func glass(_ value: Value) -> Value {
        var fields = value.fields ?? [:]
        fields["material"] = "glass"
        if fields["radius"] == nil, fields["cornerRadius"] == nil { fields["radius"] = 999 }
        return .record(fields)
    }
}

extension Typesetter {
    func segmentFace(_ e: Element) -> Face {
        var font = e.effectiveFont
        font.size = e.style.compact ? 13 : 14
        font.weight = "medium"
        return palette.face(font)
    }

    func segmentItems(_ e: Element) -> [Double] {
        let face = segmentFace(e)
        return SegmentOption.read(e.style.steps).map { Double(line($0.title, face, Ink(0, 0, 0)).size.width + Segments.inset * 2) }
    }
}

extension Painter {
    static func segmentFrames(_ e: Element, _ type: Typesetter) -> [CGRect] {
        let lens = Segments.lens, room = Double(max(0, e.frame.width - lens * 2))
        var x = lens
        return Segments.widths(type.segmentItems(e), room: room, allowance: Double(lens * 2)).map { width in
            defer { x += CGFloat(width) }
            return CGRect(x: x, y: lens, width: CGFloat(width), height: e.frame.height - lens * 2)
        }
    }

    func segments(_ e: Element, _ shown: Shown, _ c: Canvas) {
        let s = e.style, slots = Self.segmentFrames(e, type), options = SegmentOption.read(s.steps), glass = s.backdrop.fields ?? [:]
        guard slots.count == options.count, !slots.isEmpty else { return }
        let look = glass["appearance"]?.text, tinted = glass["tint"].map { $0 != .null } ?? false
        let ink = look == "dark" || tinted ? Ink(1, 1, 1) : palette.ink(.token("text"), "text")
        if !s.value.isNaN {
            var pill = shown.slot ?? Segments()
            let position = s.position ?? s.value
            let rect = pill.show(Segments.frame(at: position, slots: slots), position: position, at: time, animated: !motions.landing)
            shown.slot = pill
            if pill.live(at: time) { motions.keep() }
            c.fill(rect, Radii(Double(rect.height) / 2), ink.opaque(tinted ? 0.15 : look == "dark" || palette.isDark ? 0.1 : 0.075))
        }
        let face = type.segmentFace(e)
        for (option, slot) in zip(options, slots) {
            let label = type.line(option.title, face, ink, width: Double(slot.width))
            c.text(label, x: Double(slot.minX), y: Double(slot.midY - label.size.height / 2), width: Double(slot.width), align: .center)
        }
    }
}
