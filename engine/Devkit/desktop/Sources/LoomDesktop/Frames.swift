import Foundation
import LoomCore

extension Motions {
    func play(_ frames: LoomKeyframes, _ shown: Shown) {
        if shown.frames?.0 != frames { shown.frames = (frames, frames.since ?? (frames.globalPhase ? 0 : time)) }
        guard let start = shown.frames?.start, let x = Motions.phase(frames, time - start - frames.delay) else { return }
        keep()
        func value(_ track: String) -> Double? { frames.values[track].map { Motions.sample(frames, track, $0, at: x) } }
        var look = shown.now
        if let v = value("opacity") { look.tone.x = v }
        if let v = value("rotation") { look.tone.y = v }
        if let v = value("scale") { (look.pose.z, look.pose.w) = (v, v) }
        if let v = value("scaleX") { look.pose.z = v }
        if let v = value("scaleY") { look.pose.w = v }
        if let v = value("x") { look.pose.x = v }
        if let v = value("y") { look.pose.y = v }
        if let v = value("width").map({ max(0, $0) }) { (look.frame.x, look.frame.z) = (look.frame.x + (look.frame.z - v) * look.pivot.x, v) }
        if let v = value("height").map({ max(0, $0) }) { (look.frame.y, look.frame.w) = (look.frame.y + (look.frame.w - v) * look.pivot.y, v) }
        if let v = value("cornerRadius") { look.corners = Lanes(repeating: max(0, v)) }
        if let v = value("strokeStart") { look.trim.x = v }
        if let v = value("strokeEnd") { look.trim.y = v }
        shown.set(look)
    }

    static func phase(_ frames: LoomKeyframes, _ elapsed: Double) -> Double? {
        if let line = frames.timeline {
            let p = LoomTimingCurve(line.curve).value(at: (elapsed + frames.delay) / line.duration)
            return min(1, max(0, (line.from + (line.to - line.from) * p) / frames.duration))
        }
        guard elapsed >= 0 else { return frames.delay > 0 ? 0 : nil }
        let period = frames.duration * (frames.autoreverse ? 2 : 1), at = elapsed + frames.offset
        let plays = max(1, Double(frames.repeatCount))
        guard frames.repeatCount == .infinity || at < period * plays else { return nil }
        let x = at.truncatingRemainder(dividingBy: period) / frames.duration
        return x > 1 ? 2 - x : x
    }

    static func sample(_ frames: LoomKeyframes, _ track: String, _ values: [Double], at x: Double) -> Double {
        guard let last = values.last, values.count > 1 else { return values.first ?? 0 }
        let count = values.count - 1
        let times = frames.times.flatMap { $0.count == values.count ? $0 : nil }
        func at(_ i: Int) -> Double { times?[i] ?? Double(i) / Double(count) }
        var i = 0
        while i < count, at(i + 1) <= x { i += 1 }
        guard i < count else { return last }
        let from = at(i), span = at(i + 1) - from
        guard x > from, span > 0 else { return values[i] }
        let timing = frames.trackCurves[track] ?? frames.curves.map { $0[min(i, $0.count - 1)] } ?? frames.timing
        let p = timing == .named("linear") ? (x - from) / span : LoomTimingCurve(timing).value(at: (x - from) / span)
        return values[i] + (values[i + 1] - values[i]) * p
    }
}
