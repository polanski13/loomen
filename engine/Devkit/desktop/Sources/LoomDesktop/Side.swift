import Foundation
import LoomCore

struct Side {
    private(set) var name = ""
    private(set) var scale: Double?
    private(set) var duration: Double?
    private(set) var curve: String?
    private(set) var shift: (x: Double, y: Double)?
    private(set) var below = false

    private static let curves: Set<String> = ["linear", "easeIn", "easeOut", "easeOutCirc", "easeInOut", "spring"]
    private static let gentle = LoomCurve.Kind.spring(mass: 3, stiffness: 1000, damping: 500, springDuration: 0.5)
    private static let springy = LoomCurve.settling(mass: 5, stiffness: 900, damping: 88)
    private static let one = Lanes(repeating: 1), none = Lanes()

    static func bounce(_ duration: Double) -> LoomCurve { LoomCurve(kind: .spring(mass: 5, stiffness: 900, damping: 88, springDuration: springy), duration: max(0.001, duration), delay: 0) }
    static func soft(_ duration: Double) -> LoomCurve { LoomCurve(kind: gentle, duration: max(0.001, duration), delay: 0) }

    init(appearing transition: String) { self.init(transition.firstIndex(of: "|").map { transition[..<$0] } ?? transition[...]) }

    init?(leaving transition: String) {
        if transition == "none" { self.init(transition[...]); return }
        guard let bar = transition.firstIndex(of: "|"), transition.index(after: bar) < transition.endIndex else { return nil }
        self.init(transition[transition.index(after: bar)...])
    }

    private init(_ text: Substring) {
        let parts = text.split(separator: "+", omittingEmptySubsequences: false)
        for part in parts.dropFirst() {
            if part == "below" { below = true }
            guard let axis = part.first, axis == "x" || axis == "y", let value = Double(part.dropFirst()), value.isFinite else { continue }
            let v = max(-100_000, min(100_000, value))
            shift = axis == "x" ? (v, shift?.y ?? 0) : (shift?.x ?? 0, v)
        }
        let timed = (parts.first ?? "").split(separator: "/", omittingEmptySubsequences: false)
        let named = (timed.first ?? "").split(separator: "@", omittingEmptySubsequences: false)
        name = named.first.map(String.init) ?? ""
        scale = named.count > 1 ? Double(named[1]) : nil
        duration = timed.count > 1 ? Double(timed[1]).map { max(0.001, min(10, $0)) } : nil
        curve = timed.count > 2 && Self.curves.contains(String(timed[2])) ? String(timed[2]) : nil
    }

    static func ownFade(_ e: Element) -> LoomCurve? {
        guard e.style.transition == "fade" || e.style.transition == "opacity" else { return nil }
        return e.style.animationCurve
    }

    private var isSoft: Bool { ["softGrow", "softGrowHold", "softShrink", "nativeSoftGrow", "nativeSoftShrink"].contains(name) }

    private func pace(_ owner: Element) -> LoomCurve {
        let length = duration ?? (isSoft ? 0.3 : owner.style.animation > 0 ? owner.style.animation : 0.2)
        switch curve {
        case "spring"?: return Self.soft(length)
        case "easeOutCirc"?: return LoomCurve(kind: .bezier(0, 0.55, 0.45, 1), duration: length, delay: 0)
        case let named?: return Motions.timing(named, length)
        case nil:
            if duration == nil, case let .timing(own)? = owner.style.animationCurve?.kind { return Motions.timing(own, length) }
            return Motions.timing("easeInOut", length)
        }
    }

    private func travel(_ size: CGSize) -> (offset: Lanes, fades: Bool)? {
        let fades = name.hasSuffix("Fade")
        let w = max(0, scale ?? Double(size.width)), h = max(0, scale ?? Double(size.height))
        switch fades ? String(name.dropLast(4)) : name {
        case "slideRight": return (Lanes(w, 0, 0, 0), fades)
        case "slideLeft": return (Lanes(-w, 0, 0, 0), fades)
        case "slideBottom": return (Lanes(0, h, 0, 0), fades)
        case "slideTop": return (Lanes(0, -h, 0, 0), fades)
        default: return nil
        }
    }

    func appear(_ e: Element, _ look: Look, update: Double, at time: Double) -> [Track] {
        if name == "none" { return [] }
        let pace = pace(e)
        func fade(_ curve: LoomCurve) -> Track { Track(target: .fade, from: Self.none, to: Self.one, start: time, curve: curve) }
        func grow(_ from: Double, _ curve: LoomCurve) -> Track { Track(target: .grow, from: Lanes(repeating: scale ?? from), to: Self.one, start: time, curve: curve) }
        func drift(_ from: Lanes, _ curve: LoomCurve) -> Track { Track(target: .drift, from: from, to: Self.none, start: time, curve: curve) }
        var tracks: [Track]
        if let (offset, fades) = travel(look.size) {
            tracks = [drift(offset, pace)] + (fades ? [fade(curve == "spring" ? Motions.timing("easeOut", pace.duration) : pace)] : [])
        } else {
            switch name {
            case "softGrow", "softGrowHold", "nativeSoftGrow": tracks = [grow(0.1, Self.soft(pace.duration)), fade(Motions.timing("easeOut", 0.2))]
            case "grow": tracks = [grow(0.2, pace), fade(pace)]
            case "springGrow": tracks = [grow(0.2, Self.bounce(pace.duration)), fade(pace)]
            case "fade", "opacity": tracks = [fade(curve != nil || duration != nil ? pace : e.style.animationCurve ?? Motions.timing("linear", max(0.2, update)))]
            case "scale", "pop":
                let settle = LoomCurve.settling(mass: 1, stiffness: 100, damping: 14)
                tracks = [grow(0.6, LoomCurve(kind: .spring(mass: 1, stiffness: 100, damping: 14), duration: settle, delay: 0)), fade(Motions.timing("linear", 0.2))]
            case "bounce": tracks = [grow(0.1, Self.bounce(0.3)), fade(Motions.timing("easeOut", 0.2))]
            case "slideLeading": tracks = [drift(Lanes(-look.frame.x - look.frame.z, 0, 0, 0), Motions.timing("easeOut", 0.2)), fade(Motions.timing("easeOut", 0.2))]
            case "slide": tracks = [drift(Lanes(0, 12, 0, 0), Motions.timing("easeOut", 0.25)), fade(Motions.timing("linear", 0.25))]
            default: tracks = update > 0 ? [fade(Motions.timing("easeOut", update))] : []
            }
        }
        if let shift { tracks.append(drift(Lanes(shift.x, shift.y, 0, 0), curve == nil ? e.style.animationCurve ?? pace : pace)) }
        return tracks
    }

    func leave(_ owner: Element, _ shown: Shown, at time: Double) -> [Track] {
        if name == "none" { return [] }
        let pace = pace(owner), extra = shown.extra
        func fade(_ curve: LoomCurve) -> Track { Track(target: .fade, from: Lanes(repeating: extra.opacity), to: Self.none, start: time, curve: curve, holds: true) }
        func shrink(_ to: Double, _ curve: LoomCurve) -> Track { Track(target: .grow, from: Lanes(repeating: extra.scale), to: Lanes(repeating: scale ?? to), start: time, curve: curve, holds: true) }
        func drift(_ to: Lanes, _ curve: LoomCurve) -> Track { Track(target: .drift, from: Lanes(extra.dx, extra.dy, 0, 0), to: to, start: time, curve: curve, holds: true) }
        if let (offset, fades) = travel(shown.look.size) {
            return [drift(offset, pace)] + (fades ? [fade(curve == "spring" ? Motions.timing("easeOut", pace.duration) : pace)] : [])
        }
        var tracks = [fade(isSoft ? Motions.timing("easeOut", 0.2) : pace)]
        switch name {
        case "softShrink", "nativeSoftShrink": tracks.append(shrink(0.1, Self.soft(pace.duration)))
        case "shrink": tracks.append(shrink(0.2, pace))
        case "springShrink": tracks.append(shrink(0.2, Self.bounce(pace.duration)))
        default: break
        }
        if let shift { tracks.append(drift(Lanes(shift.x, shift.y, 0, 0), pace)) }
        return tracks
    }

    static func swap(_ name: String, _ duration: Double) -> (name: String, curve: LoomCurve)? {
        name.isEmpty ? nil : (name, Motions.timing(name == "fadeWithDefaultTiming" ? "linear" : "easeOut", name == "flipOrFade" ? 0.2 : duration > 0 ? duration : 0.18))
    }

    private static func entry(_ name: String, _ size: CGSize) -> Lanes? {
        switch name {
        case "pushFromLeft": return Lanes(-Double(size.width), 0, 0, 0)
        case "pushFromRight": return Lanes(Double(size.width), 0, 0, 0)
        case "moveInFromTop": return Lanes(0, -Double(size.height), 0, 0)
        default: return nil
        }
    }

    static func swapIn(_ name: String, _ size: CGSize, _ curve: LoomCurve, at time: Double) -> [Track] {
        if let from = entry(name, size) { return [Track(target: .drift, from: from, to: none, start: time, curve: curve)] }
        return [Track(target: .fade, from: none, to: one, start: time, curve: curve)]
    }

    static func swapOut(_ name: String, _ size: CGSize, _ curve: LoomCurve, at time: Double) -> [Track] {
        if let from = entry(name, size), name != "moveInFromTop" { return [Track(target: .drift, from: none, to: none - from, start: time, curve: curve, holds: true)] }
        return [Track(target: .fade, from: one, to: none, start: time, curve: curve, holds: true)]
    }
}
