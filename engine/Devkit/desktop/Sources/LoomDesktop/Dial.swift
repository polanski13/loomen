import CLoomHost
import Foundation
import LoomCore
import LoomGeometry

struct Dial {
    enum Figure: Equatable {
        case none, remote, fetching, impossible, play, success, icon(String)

        init(_ name: String, icon: String) {
            switch name {
            case "remote", "download": self = .remote
            case "fetching", "loading", "cancel": self = .fetching
            case "impossible", "impossibleFetching": self = .impossible
            case "play": self = .play
            case "success", "done", "check": self = .success
            case "icon" where !icon.isEmpty: self = .icon(icon)
            default: self = .none
            }
        }

        var loads: Bool { self == .fetching || self == .impossible }
        var bend: CGFloat? { self == .remote ? 0 : self == .fetching ? 1 : nil }
    }

    struct Part: Equatable {
        var figure: Figure
        var bend: CGFloat?
        var alpha = 1.0, scale = 1.0
    }

    static let turning = Double.pi

    private(set) var figure = Figure.none
    private var known = false
    private var ring = RadialProgressRingMotion()
    private var bend: CGFloat = 0
    private var bending: RadialProgressTrack?
    private var left: Part?
    private var swap: RadialProgressTrack?
    private var began: Double?

    mutating func show(_ next: Figure, progress: Double, force: Bool, twist: Bool, clockwise: Bool, animated: Bool, at time: Double) {
        settle(at: time)
        let old = figure, moves = animated && known && old != next
        (figure, known) = (next, true)
        if moves, swap == nil, old.bend != nil, let to = next.bend {
            bending = RadialProgressTrack(from: bend, to: to, start: time, delay: 0, duration: 0.3 * Double(max(0.35, abs(to - bend))), curve: .easeOut)
        } else if old != next {
            left = moves ? Part(figure: old, bend: old.bend != nil && swap == nil ? bend : nil) : nil
            swap = moves ? RadialProgressTrack(from: 0, to: 1, start: time, delay: 0, duration: 0.22, curve: .easeOut) : nil
            (bending, bend) = (nil, next.bend ?? (next.loads ? 1 : 0))
        }
        if next.loads {
            ring.setFetching(CGFloat(twist ? max(progress, 0.05) : progress), force: force, entering: !old.loads, clockwise: clockwise, animated: moves, preserveFadeIn: true, at: time)
            began = twist ? began ?? time : nil
        } else if ring.setIdle(returningToRemote: next == .remote, animated: moves, at: time) {
            began = nil
        }
    }

    private mutating func settle(at time: Double) {
        _ = ring.advance(to: time)
        if ring.alpha == 0, !figure.loads { began = nil }
        if let track = bending {
            bend = track.value(at: time)
            if track.isFinished(at: time) { bending = nil }
        }
        if let track = swap, track.isFinished(at: time) { (swap, left) = (nil, nil) }
    }

    func parts(at time: Double) -> [Part] {
        guard let swap, var left else { return [Part(figure: figure, bend: bending == nil ? nil : bend)] }
        let passed = Double(swap.value(at: time))
        (left.alpha, left.scale) = (1 - passed, 1 - 0.4 * passed)
        return [left, Part(figure: figure, alpha: passed, scale: 0.6 + 0.4 * passed)]
    }

    func arc(at time: Double) -> (alpha: Double, share: Double, turn: Double)? {
        guard ring.alpha > 0.001 else { return nil }
        return (Double(min(1, ring.alpha)), Double(ring.displayedProgress), began.map { ((time - $0) * Self.turning).truncatingRemainder(dividingBy: 2 * .pi) } ?? 0)
    }

    var live: Bool { ring.isAnimating || bending != nil || swap != nil || began != nil }
}

extension Painter {
    func dial(_ e: Element, _ shown: Shown, _ c: Canvas, _ rect: CGRect) {
        let s = e.style, side = Double(rect.width), ink = palette.ink(s.foreground ?? s.tint, "white")
        guard side > 0 else { return }
        var dial = shown.dial ?? Dial()
        dial.show(Dial.Figure(s.text, icon: s.image), progress: min(1, max(0, Double(s.progress ?? s.value))), force: s.force, twist: s.twist, clockwise: s.clockwise,
                  animated: s.animated && !motions.landing, at: time)
        shown.dial = dial
        if dial.live { motions.keep() }
        if let back = palette.ink(s.background) { c.fill(rect, Radii(side / 2), back) }
        var c = c
        c.t = Affine.translation(Double(rect.minX), Double(rect.minY)).then(c.t)
        let middle = CGPoint(x: side / 2, y: side / 2), width = Double(s.lineWidth ?? 2)
        for part in dial.parts(at: time) where part.alpha > 0.001 {
            var inner = c
            inner.alpha *= part.alpha
            inner.t = Affine.translation(-side / 2, -side / 2).then(.scale(part.scale, part.scale)).then(.translation(side / 2, side / 2)).then(c.t)
            draw(e, part, inner, side, width: width, twist: s.twist, ink)
        }
        guard let arc = dial.arc(at: time) else { return }
        c.alpha *= arc.alpha
        let from = arc.turn - .pi / 2
        let radius = Double(RadialProgressGlyphGeometry.ringPathDiameter(diameter: rect.width, lineWidth: CGFloat(width), twist: s.twist)) / 2
        c.arc(middle, radius, from, from + (s.clockwise ? 2 : -2) * .pi * arc.share, width: width, ink)
    }

    private func draw(_ e: Element, _ part: Dial.Part, _ c: Canvas, _ side: Double, width: Double, twist: Bool, _ ink: Ink) {
        let d = CGFloat(side), inner = RadialProgressGlyphGeometry.ringInnerRadius(diameter: d, lineWidth: CGFloat(width), twist: twist)
        if let bend = part.bend {
            let figure = RadialProgressGlyphGeometry.morph(diameter: d, ringInnerRadius: inner, value: bend)
            c.lines([[figure.stem.from, figure.stem.to], [figure.first.from, figure.first.to], [figure.second.to, figure.second.from]], width: Double(figure.lineWidth), ink)
            return
        }
        switch part.figure {
        case .none, .impossible: break
        case .fetching where !e.style.cancelIcon.isEmpty: picture(e, e.style.cancelIcon, c, side)
        case .fetching:
            let cross = RadialProgressGlyphGeometry.cross(diameter: d, ringInnerRadius: inner)
            c.lines([[cross.first.from, cross.first.to], [cross.second.from, cross.second.to]], width: Double(cross.lineWidth), ink)
        case .remote:
            let f = d / 50, x = d / 2, end = d / 2 + 10 * f, wing = 7.5 * f
            c.lines([[LoomPoint(x: x, y: d / 2 - 8 * f), LoomPoint(x: x, y: end - 1)], [LoomPoint(x: x - wing, y: end - wing), LoomPoint(x: x, y: end), LoomPoint(x: x + wing, y: end - wing)]],
                    width: d < 24 ? 1.3 : 2, ink)
        case .success:
            let small = d < 36, x = d / 2 - (small ? 7 : 10), y = d / 2 + 1, turn: CGFloat = small ? 4.5 : 7
            let tip = LoomPoint(x: x + turn + (small ? 10 : 15) * 1.005, y: y + turn - (small ? 11 : 16) * 1.005)
            c.lines([[tip, LoomPoint(x: x + turn, y: y + turn), LoomPoint(x: x, y: y)]], width: abs(d - 32) < 0.1 ? 2 : 2.5, ink)
        case .play:
            var c = c
            let k = side < 40 ? side / 50 : 1
            c.t = Affine.translation(-7.5, -9).then(.scale(k, k)).then(.translation(side / 2 + 1.5, side / 2)).then(c.t)
            c.triangle(ink)
        case let .icon(name): picture(e, name, c, side)
        }
    }

    private func picture(_ e: Element, _ name: String, _ c: Canvas, _ side: Double) {
        guard let size = images.size(name) else { return }
        let shift = e.style.iconOffset
        let x = ((side - Double(size.width)) / 2).rounded() + Double(shift.x), y = ((side - Double(size.height)) / 2).rounded() + Double(shift.y)
        image(e, name, c, CGRect(origin: CGPoint(x: x, y: y), size: size), Radii())
    }
}

extension Canvas {
    func lines(_ lines: [[LoomPoint]], width: Double, _ ink: Ink) {
        loom_path_begin()
        for line in lines {
            guard let first = line.first else { continue }
            move(Double(first.x), Double(first.y))
            for point in line.dropFirst() { self.line(Double(point.x), Double(point.y)) }
        }
        loom_path_stroke(ink.faded(alpha).packed, Float(width * t.magnitude), 1, 1)
    }

    func triangle(_ ink: Ink) {
        loom_path_begin()
        move(1.71891969, 0.209353049)
        cubic(0.769586558, -0.350676705, 0, 0.0908839327, 0, 1.18800046)
        line(0, 16.8564753)
        cubic(0, 17.9569971, 0.750549162, 18.357187, 1.67393713, 17.7519379)
        line(14.1073836, 9.60224049)
        cubic(15.0318735, 8.99626906, 15.0094718, 8.04970371, 14.062401, 7.49100858)
        loom_path_close()
        loom_path_fill(ink.faded(alpha).packed, false)
    }
}
