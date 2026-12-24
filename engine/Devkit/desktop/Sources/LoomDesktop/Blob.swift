import CLoomHost
import Foundation
import LoomCore

struct Blob {
    static let corners = 8
    private static let decay = 0.9, growing = Side.bounce(0.6), idle: [ClosedRange<Double>] = [0...0, 0.7...0.8, 0.8...0.9]
    private static let smoothness = 4 / 3 * tan(Double.pi / 16) / sin(Double.pi / 8) / 2

    struct Wave {
        let scale: ClosedRange<Double>
        fileprivate(set) var from: [CGPoint] = []
        fileprivate(set) var to: [CGPoint] = []
        fileprivate(set) var begin = 0.0
        fileprivate(set) var duration = 0.0
        fileprivate(set) var push = 0.0

        var visible: Bool { scale.upperBound > 0 }

        func points(at time: Double) -> [CGPoint] {
            guard duration > 0 else { return from }
            let part = Blob.ease((time - begin) / duration)
            return zip(from, to).map { CGPoint(x: $0.x + ($1.x - $0.x) * part, y: $0.y + ($1.y - $0.y) * part) }
        }
    }

    private(set) var waves: [Wave] = []
    private(set) var center: ClosedRange<Double> = 0...0
    private var seed: UInt64
    private var ranges: [ClosedRange<Double>] = []
    private var active = false
    private var raw = Double.nan
    private var level = (value: 0.0, target: 0.0, at: 0.0)
    private var grow: Track?

    init(seed: UInt64 = 0x9E37_79B9_7F4A_7C15) { self.seed = seed | 1 }

    static func ranges(_ value: Value) -> [ClosedRange<Double>] {
        guard let list = value.asList, list.count == 3 else { return idle }
        return zip(list, idle).map { pair, fallback in
            let ends = pair.asList ?? [], low = ends.first?.asDouble ?? fallback.lowerBound, high = ends.dropFirst().first?.asDouble ?? ends.first?.asDouble ?? fallback.upperBound
            return max(0, min(low, high))...max(0, low, high)
        }
    }

    static func ease(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        var low = 0.0, high = 1.0
        for _ in 0..<24 {
            let t = (low + high) / 2
            if 3 * 0.58 * (1 - t) * t * t + t * t * t < x { low = t } else { high = t }
        }
        let t = (low + high) / 2
        return t * t * (3 - 2 * t)
    }

    mutating func show(_ spans: [ClosedRange<Double>], level next: Double, active running: Bool, size: CGSize, at time: Double) {
        if spans != ranges {
            ranges = spans
            center = spans[0]
            waves = [Wave(scale: spans[2]), Wave(scale: spans[1])]
            active = false
        }
        if next != raw {
            raw = next
            for index in waves.indices { waves[index].push = max(waves[index].push, next) }
            level = (loudness(at: time), next, time)
        }
        if running != active {
            for index in waves.indices { waves[index].from = waves[index].points(at: time); waves[index].duration = 0 }
            level = (loudness(at: time), level.target, time)
            active = running
            grow = running ? Track(target: .grow, from: Lanes(repeating: 0.1), to: Lanes(repeating: 1), start: time, curve: Self.growing) : nil
        }
        for index in waves.indices where waves[index].visible { turn(index, size, at: time) }
    }

    func loudness(at time: Double) -> Double {
        let kept = pow(Self.decay, max(0, time - level.at) * 60)
        return level.value * kept + level.target * (1 - kept)
    }

    func growth(at time: Double) -> Double { max(0, grow?.value(at: time).x ?? 1) }

    private mutating func turn(_ index: Int, _ size: CGSize, at time: Double) {
        if waves[index].from.isEmpty { waves[index].from = ring(size) }
        guard active, time >= waves[index].begin + waves[index].duration || waves[index].duration == 0 else { return }
        let wave = waves[index], late = time - wave.begin - wave.duration, duration = 1 / (1.5 + 5.5 * wave.push)
        if wave.duration > 0 { waves[index].from = wave.to }
        waves[index].begin = wave.duration > 0 && late < duration ? wave.begin + wave.duration : time
        (waves[index].to, waves[index].duration, waves[index].push) = (ring(size), duration, 0)
    }

    private mutating func random(_ limit: UInt64) -> Double {
        seed ^= seed >> 12
        seed ^= seed << 25
        seed ^= seed >> 27
        return Double((seed &* 2_685_821_657_736_338_717) >> 32 % limit)
    }

    private mutating func ring(_ size: CGSize) -> [CGPoint] {
        let angle = 2 * Double.pi / Double(Self.corners), low = 1 / 1.1, start = angle * random(100) / 100
        return (0..<Self.corners).map { index in
            let reach = (low + random(1000) / 1000 * (1 - low)) / 2, spread = angle * 0.1
            let at = start + Double(index) * (angle + angle * (spread * random(100) / 100 - spread / 2))
            return CGPoint(x: sin(at) * reach * size.width, y: cos(at) * reach * size.height)
        }
    }

    static func curves(_ points: [CGPoint]) -> [(CGPoint, CGPoint, CGPoint)] {
        let count = points.count
        guard count > 2 else { return [] }
        let handles = points.indices.map { index -> (enter: CGPoint, leave: CGPoint) in
            let before = points[(index + count - 1) % count], here = points[index], after = points[(index + 1) % count]
            let dx = after.x - before.x, dy = after.y - before.y, length = max(1e-9, (dx * dx + dy * dy).squareRoot())
            func reach(_ other: CGPoint) -> CGFloat { smoothness * ((here.x - other.x) * (here.x - other.x) + (here.y - other.y) * (here.y - other.y)).squareRoot() / length }
            let back = reach(before), forth = reach(after)
            return (CGPoint(x: here.x - dx * back, y: here.y - dy * back), CGPoint(x: here.x + dx * forth, y: here.y + dy * forth))
        }
        return points.indices.map { (handles[$0].leave, handles[($0 + 1) % count].enter, points[($0 + 1) % count]) }
    }
}

extension Painter {
    func blob(_ e: Element, _ shown: Shown, _ c: Canvas, _ rect: CGRect) {
        let s = e.style, loudest = s.maxValue > 0 ? Double(s.maxValue) : 1
        var blob = shown.blob ?? Blob()
        blob.show(Blob.ranges(s.blobs), level: min(1, max(0, Double(s.value) / loudest)), active: s.animated, size: rect.size, at: time)
        shown.blob = blob
        let ink = palette.ink(s.foreground ?? s.tint, "accent"), level = blob.loudness(at: time), growth = blob.growth(at: time)
        let x = Double(rect.midX), y = Double(rect.midY)
        for (wave, faded) in zip(blob.waves, [0.15, 0.3]) where wave.visible {
            let scale = growth * (wave.scale.lowerBound + (wave.scale.upperBound - wave.scale.lowerBound) * level), points = wave.points(at: time)
            guard let first = points.first else { continue }
            loom_path_begin()
            c.move(x + first.x * scale, y + first.y * scale)
            for (a, b, p) in Blob.curves(points) { c.cubic(x + a.x * scale, y + a.y * scale, x + b.x * scale, y + b.y * scale, x + p.x * scale, y + p.y * scale) }
            loom_path_close()
            loom_path_fill(ink.faded(faded * c.alpha).packed, false)
        }
        if blob.center.upperBound > 0 {
            let radius = Double(min(rect.width, rect.height)) / 2 * (blob.center.lowerBound + (blob.center.upperBound - blob.center.lowerBound) * level)
            c.fill(CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2), Radii(radius), ink)
        }
        if s.animated { again(1.0 / 60) }
    }
}
