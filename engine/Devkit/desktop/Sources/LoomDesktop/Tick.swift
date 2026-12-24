import Foundation
import LoomCore

struct Tick {
    static let small = 0.2
    private static let fading = Motions.timing("easeOut", 0.2), growing = Side.bounce(0.3)

    private(set) var on = false
    private var fade: Track?
    private var grow: Track?
    private var known = false

    mutating func show(_ next: Bool, at time: Double, animated: Bool) {
        defer { (on, known) = (next, true) }
        guard next != on else { return }
        guard known, animated else { (fade, grow) = (nil, nil); return }
        let now = look(at: time)
        fade = Track(target: .fade, from: Lanes(repeating: now.opacity), to: Lanes(repeating: next ? 1 : 0), start: time, curve: Self.fading)
        grow = Track(target: .grow, from: Lanes(repeating: now.scale), to: Lanes(repeating: next ? 1 : Self.small), start: time, curve: Self.growing)
    }

    func look(at time: Double) -> (opacity: Double, scale: Double) {
        (min(1, max(0, fade?.value(at: time).x ?? (on ? 1 : 0))), max(0, grow?.value(at: time).x ?? (on ? 1 : Self.small)))
    }

    func live(at time: Double) -> Bool { max(fade?.end ?? 0, grow?.end ?? 0) > time }
}

extension Painter {
    func tick(_ e: Element, _ shown: Shown, _ c: Canvas, _ rect: CGRect) {
        let s = e.style
        var tick = shown.mark ?? Tick()
        tick.show(s.value != 0, at: time, animated: !motions.landing)
        shown.mark = tick
        if tick.live(at: time) { motions.keep() }
        image(e, s.image, c, centred(s.image, rect), Radii())
        let look = tick.look(at: time)
        guard look.opacity > 0 else { return }
        var c = c
        c.alpha *= look.opacity
        let x = Double(rect.midX), y = Double(rect.midY)
        c.t = Affine.translation(-x, -y).then(.scale(look.scale, look.scale)).then(.translation(x, y)).then(c.t)
        image(e, s.checkmark, c, centred(s.checkmark, rect), Radii())
    }

    private func centred(_ name: String, _ rect: CGRect) -> CGRect {
        guard let size = images.size(name) else { return rect }
        return CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
    }
}
