import CLoomHost
import Foundation
import LoomCore

struct Pie {
    struct Slice: Equatable {
        var id: String
        var count: Int64
        var color: ColorRef?
        var particle = ""
    }

    struct Wedge: Equatable {
        var index: Int
        var from: Double
        var to: Double
        var share: Double
        var percent: Int

        func holds(_ angle: Double, margin: Double) -> Bool {
            let turn = (angle - from).truncatingRemainder(dividingBy: 2 * .pi), ahead = turn < 0 ? turn + 2 * .pi : turn
            return share == 1 || ahead >= margin && ahead <= to - from - margin
        }
    }

    static let limit = 256
    static let most: Int64 = 1 << 50

    private(set) var slices: [Slice] = []
    private(set) var born = 0.0
    private var counts: [String: (value: Int64, time: Double)] = [:]
    private var start = 0.0
    private var steps = 0
    var live: Bool { !counts.isEmpty }

    static func read(_ value: Value) -> [Slice] {
        (value.asList ?? []).prefix(limit).enumerated().compactMap { index, item in
            guard case let .record(r) = item else { return nil }
            let count = r["count"]?.asDouble ?? 0
            return Slice(
                id: r["id"]?.text ?? String(index), count: count.isFinite ? Int64(max(0, min(Double(most), count))) : 0, color: r["color"].flatMap { ColorRef($0) },
                particle: r["particle"]?.asString ?? "")
        }
    }

    mutating func show(_ next: [Slice], at time: Double) {
        guard next != slices else { return }
        let old = Dictionary(slices.map { ($0.id, $0) }) { first, _ in first }
        if slices.isEmpty {
            born = time
            let mean = next.reduce(0) { $0 + $1.count / Int64(next.count) }
            for slice in next { counts[slice.id] = (mean, 0) }
        } else {
            for slice in next where old[slice.id] != slice { counts[slice.id] = (counts[slice.id]?.value ?? old[slice.id]?.count ?? 0, 0) }
        }
        let known = Set(next.map(\.id))
        counts = counts.filter { known.contains($0.key) }
        slices = next
        (start, steps) = (time, 0)
        advance(to: time)
    }

    mutating func advance(to time: Double) {
        guard live else { return }
        let due = 1 + Int(max(0, min(600, (time - start) * 60 + 0.0001)))
        let targets = Dictionary(slices.map { ($0.id, $0.count) }) { first, _ in first }
        while steps < due, live {
            for (id, now) in counts {
                let moment = now.time + 0.016 / 3, part = Double((targets[id] ?? now.value) - now.value) * Double(LoomGlassWaveModel.ease(moment))
                let change = Int64(part.rounded(.awayFromZero))
                counts[id] = change == 0 ? nil : (now.value + change, moment)
            }
            steps += 1
        }
    }

    func shown(_ slice: Slice) -> Int64 { counts[slice.id]?.value ?? slice.count }

    var wedges: [Wedge] {
        let counts = slices.map { max(0, Double(shown($0))) }, total = counts.reduce(0, +)
        guard total > 0 else { return [] }
        var from = Double.pi / 3
        return counts.enumerated().compactMap { index, count in
            guard count > 0 else { return nil }
            let share = count / total, to = from + 2 * .pi * share
            defer { from = to }
            return Wedge(index: index, from: from, to: to, share: share, percent: Int(count * 100 / total))
        }
    }
}

struct PieDust {
    struct Life {
        var speed: Double
        var alpha: Double
        var scale: Double
        var length: Double { (110 - PieDust.inner) / speed }
    }

    struct Speck {
        var angle: Double
        var distance: Double
        var alpha: Double
        var scale: Double
    }

    struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return z ^ (z >> 31)
        }
    }

    static let inner = 42.0
    private static let turns = 8
    private static let cycles: [[Life]] = {
        var g = Seeded(state: 0x5049_4543_4841_5254)
        return (0..<3).map { _ in
            (0..<8).map { _ in Life(speed: .random(in: 20..<40, using: &g), alpha: .random(in: 0.1..<0.4, using: &g), scale: .random(in: 0.5...1, using: &g) * 0.22) }
        }
    }()

    static func specks(_ age: Double) -> [Speck] {
        cycles.enumerated().flatMap { track, cycle in
            let total = cycle.reduce(0) { $0 + $1.length }
            return (0..<turns).map { turn in
                var left = (age + 997 - Double(turn) * 0.37).truncatingRemainder(dividingBy: total), at = 0
                while at < cycle.count - 1, left >= cycle[at].length {
                    left -= cycle[at].length
                    at += 1
                }
                let life = cycle[at], angle = Double(track) / 24 * 2 * .pi + Double(turn) / Double(turns) * 2 * .pi
                return Speck(angle: angle, distance: inner + left * life.speed, alpha: life.alpha, scale: life.scale)
            }
        }
    }
}

extension Canvas {
    func wedge(_ center: CGPoint, inner: Double, outer: Double, _ w: Pie.Wedge, _ ink: Ink) {
        guard outer > inner, w.to > w.from else { return }
        loom_path_begin()
        let start = spoke(center, outer, w.from)
        move(start.x, start.y)
        bend(center, outer, w.from, w.to)
        let end = spoke(center, inner, w.to)
        line(end.x, end.y)
        bend(center, inner, w.to, w.from)
        loom_path_close()
        loom_path_fill(ink.faded(alpha).packed, false)
    }

    func outline(_ center: CGPoint, outer: Double, _ w: Pie.Wedge, width: Double, _ ink: Ink) {
        loom_path_begin()
        move(Double(center.x), Double(center.y))
        let start = spoke(center, outer, w.from)
        line(start.x, start.y)
        bend(center, outer, w.from, w.to)
        loom_path_close()
        loom_path_stroke(ink.faded(alpha).packed, Float(width * t.magnitude), 1, 0)
    }

    private func spoke(_ center: CGPoint, _ radius: Double, _ angle: Double) -> (x: Double, y: Double) {
        (Double(center.x) + cos(angle) * radius, Double(center.y) + sin(angle) * radius)
    }

    private func bend(_ center: CGPoint, _ radius: Double, _ from: Double, _ to: Double) {
        let count = max(1, Int((abs(to - from) / (.pi / 4)).rounded(.up))), step = (to - from) / Double(count), k = 4.0 / 3 * tan(step / 4) * radius
        for i in 0..<count {
            let a = from + Double(i) * step, b = a + step, p = spoke(center, radius, a), q = spoke(center, radius, b)
            cubic(p.x - sin(a) * k, p.y + cos(a) * k, q.x + sin(b) * k, q.y - cos(b) * k, q.x, q.y)
        }
    }
}

extension Painter {
    func pie(_ e: Element, _ shown: Shown, _ c: Canvas, _ rect: CGRect) {
        let s = e.style, side = Double(min(rect.width, rect.height)), width = Double(s.lineWidth ?? 1)
        guard side > 0 else { return }
        var pie = shown.pie ?? Pie()
        pie.show(Pie.read(s.steps), at: time)
        pie.advance(to: time)
        shown.pie = pie
        let center = CGPoint(x: rect.midX, y: rect.midY), inner = side / 5, outer = max(inner, side / 2 - width - 8)
        let rim = palette.ink(s.borderColor, "background"), ink = palette.ink(s.tint, "white"), wedges = pie.wedges
        let specks = PieDust.specks(time - pie.born)
        var dusty = false
        for wedge in wedges {
            let slice = pie.slices[wedge.index], middle = (wedge.from + wedge.to) / 2
            c.wedge(center, inner: inner, outer: outer, wedge, palette.ink(slice.color, "accent"))
            if case let .vector(vector, _)? = slice.particle.isEmpty ? nil : images.art(slice.particle) {
                dusty = true
                for speck in specks where wedge.holds(speck.angle, margin: 4 / speck.distance) && speck.distance < outer - 3 {
                    let size = Double(vector.size.width) / 2 * speck.scale, x = Double(center.x) + cos(speck.angle) * speck.distance, y = Double(center.y) + sin(speck.angle) * speck.distance
                    var faint = c
                    faint.alpha *= speck.alpha
                    faint.vector(vector, CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size), current: ink, tint: nil)
                }
            }
            c.outline(center, outer: outer, wedge, width: width, rim)
            guard wedge.share >= 0.04, wedge.share != 1 else { continue }
            let part = min(Double.pi / 4, 1), size = (4 + (outer / 7 - 4) * part).rounded(.down), reach = (outer - 5) / 2 * (2 - part) + 15
            let label = type.line("\(wedge.percent)%", Face(family: Palette.system, size: size, weight: 400), ink), wide = Double(label.size.width)
            c.text(label, x: Double(center.x) + cos(middle) * reach - wide / 2, y: Double(center.y) + sin(middle) * reach - Double(label.size.height) / 2, width: wide, align: .start)
        }
        if !s.text.isEmpty { total(s.text, palette.ink(e.effectiveForeground, "text"), c, center, side / 2.5) }
        if pie.live || dusty { again(1.0 / 60) }
    }

    private func total(_ text: String, _ ink: Ink, _ c: Canvas, _ center: CGPoint, _ limit: Double) {
        var size = 15.0
        var block = type.line(text, Face(family: Palette.system, size: size, weight: 400), ink)
        while Double(block.size.width) > limit, size > 1 {
            size -= 1
            block = type.line(text, Face(family: Palette.system, size: size, weight: 400), ink)
        }
        let box = block.size
        c.text(block, x: (Double(center.x) - Double(box.width) / 2).rounded(), y: (Double(center.y) - Double(box.height) / 2).rounded(), width: Double(box.width), align: .start)
    }
}
