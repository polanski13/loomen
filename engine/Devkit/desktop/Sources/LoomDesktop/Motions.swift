import Foundation
import LoomCore

final class Shown {
    fileprivate(set) var look: Look
    fileprivate(set) var now: Look
    fileprivate(set) var extra = Extra()
    fileprivate(set) var tracks: [Track] = []
    fileprivate(set) var ghosts: [Ghost] = []
    fileprivate(set) weak var host: Shown?
    fileprivate(set) var order = 0
    fileprivate(set) var tick = 0
    fileprivate var rest = 0, before = 0
    fileprivate(set) var born = 0
    fileprivate(set) var shift = 0.0
    fileprivate(set) var slip = 0.0
    fileprivate(set) var swap: (at: Int, name: String, curve: LoomCurve)?
    var frames: (LoomKeyframes, start: Double)?
    fileprivate(set) var transition = ""
    fileprivate(set) var pace = 0.0
    fileprivate(set) var next = 0
    var quake: Quake?
    var words: Words?
    var pie: Pie?
    var mark: Tick?
    var slot: Segments?
    var dial: Dial?
    var blob: Blob?
    var pops: Pops?
    var seen = true, replaced = false
    var roll = (x: 0.0, y: 0.0)
    var hosts = false
    var patience = 0
    var reach: CGRect?
    #if os(WASI) && !LOOM_RECORD
    var kept: Kept?
    var strip: Strip?
    var stripless = 0, penalty = 60, lively = false
    func forget() { (kept, reach) = (nil, nil) }
    #else
    func forget() {}
    #endif
    var still: Bool { !animated && extra == Extra() && ghosts.isEmpty }
    var animated: Bool { !tracks.isEmpty || frames != nil }

    struct Ghost {
        let element: Element
        let order: Int
        let until: Double
        let below: Bool
    }

    init(_ look: Look) {
        self.look = look
        now = look
    }

    func value(_ target: Track.Target, or rest: Lanes, at time: Double) -> Lanes { tracks.last { $0.target == target }?.value(at: time) ?? rest }

    func play(_ track: Track) {
        tracks.removeAll { $0.target == track.target }
        tracks.append(track)
    }

    func set(_ look: Look) { now = look }

    fileprivate func stop(_ target: Track.Target) { tracks.removeAll { $0.target == target } }

    fileprivate func sample(at time: Double) -> Bool {
        now = look
        let push = quake?.offset(at: time)
        extra = Extra(dx: push ?? 0, dy: slip)
        if push == nil { quake = nil }
        var live = push != nil
        guard !tracks.isEmpty else { return live }
        for track in tracks {
            let v = track.value(at: time)
            switch track.target {
            case let .part(part): now[part] = v
            case .fade: extra.opacity *= v.x
            case .grow, .press: extra.scale *= v.x
            case .drift: (extra.dx, extra.dy) = (extra.dx + v.x, extra.dy + v.y)
            }
            if time < track.end { live = true }
        }
        tracks.removeAll { !$0.holds && time >= $0.end }
        return live
    }
}

final class Motions {
    private var duration = 0.0
    private var curve: LoomCurve?
    private var explicit = false
    private(set) var landing = true
    private var removed: [Element] = []
    private var changed: [Element] = []
    private var fresh: [Element] = []
    private var scrolls: [Element] = []
    private var offsets: [ObjectIdentifier: Double] = [:]
    private var matched = Matched()
    private var tick = 0
    private(set) var time = 0.0
    private(set) var live = false
    private(set) var notes = 0
    let structural: Double

    init(structural: Double = 0) { self.structural = max(0, min(2, structural)) }

    static func timing(_ name: String, _ duration: Double) -> LoomCurve { LoomCurve(kind: .timing(name), duration: duration, delay: 0) }

    func hold(at time: Double, landing: Bool) {
        self.time = time
        self.landing = landing || tick == 0
        offsets = Dictionary(scrolls.map { (ObjectIdentifier($0), Double($0.scrollOffset.y)) }) { $1 }
        scrolls.removeAll(keepingCapacity: true)
    }

    var awaiting: Bool { !matched.isEmpty }
    func land() { landing = true }
    func keep() { live = true }

    func calm(_ body: () -> Void) -> Bool {
        let was = live
        live = false
        body()
        defer { live = live || was }
        return !live
    }

    func rest(_ shown: Shown) { shown.rest = shown.before }

    #if os(WASI) && !LOOM_RECORD
    func aside(_ body: () -> Void) {
        let was = live
        body()
        live = was
    }

    func alone(_ shown: Shown, in host: Shown, _ body: () -> Void) {
        let (last, order, before, next) = (shown.tick, shown.order, host.before, host.next)
        host.before = last
        body()
        (shown.tick, shown.order, shown.rest, host.before, host.next) = (last, order, tick, before, next)
    }
    #endif

    func note(_ result: UpdateResult) {
        if !result.changed.isEmpty || !result.removed.isEmpty { notes += 1 }
        if result.animation > 0 {
            explicit = true
            duration = max(duration, result.animation)
            curve = result.animationCurve ?? curve
        }
        removed += result.removed
        changed += result.changed
    }

    func begin() {
        live = false
        if !explicit, structural > 0, !removed.isEmpty || changed.contains(where: { $0.dirty.contains(.children) }) { duration = structural }
        if landing {
            (duration, curve, explicit) = (0, nil, false)
        } else {
            matched.collect(removed, drawn: drawn)
            for root in removed { retire(root) }
        }
        removed = []
        tick += 1
    }

    func end() {
        for e in changed { e.dirty = [] }
        for e in fresh {
            e.dirty = []
            var parent = e.parent
            while let p = parent, p.kind.isTransparent {
                p.dirty = []
                parent = p.parent
            }
        }
        (changed, fresh) = ([], [])
        matched.clear()
        (duration, curve, explicit, landing) = (0, nil, false, false)
    }

    private var update: LoomCurve { curve ?? Motions.timing("easeOut", duration) }

    func show(_ e: Element, _ look: Look, in host: Shown?, ghost: Bool) -> Shown {
        let known = e.renderObject as? Shown
        let shown: Shown, last: Int
        if let known, known.tick == host?.before ?? (tick - 1) || ghost {
            (shown, last) = (known, known.tick)
            if !ghost { follow(e, shown, look, by: host?.shift ?? 0) }
        } else {
            (shown, last) = (Shown(look), tick - 1)
            shown.born = tick
            e.renderObject = shown
            fresh.append(e)
            if known == nil, !landing, !Motions.scrolledIn(e), !arrive(e, shown, in: host) { appear(e, shown, in: host) }
        }
        if !ghost {
            shown.host = host
            shown.order = host?.next ?? 0
            host?.next += 1
        }
        shown.tick = tick
        (shown.before, shown.rest) = (shown.rest > 0 ? shown.rest : last, 0)
        shown.next = 0
        (shown.transition, shown.pace) = e.kind == .text ? ("", 0) : (e.style.contentTransition, e.style.animation)
        if shown.sample(at: time) { live = true }
        if let frames = e.style.keyframes { play(frames, shown) } else { shown.frames = nil }
        return shown
    }

    func scroll(_ e: Element, _ shown: Shown) {
        scrolls.append(e)
        shown.shift = offsets[ObjectIdentifier(e)].map { Double(e.scrollOffset.y) - $0 } ?? 0
        guard shown.shift != 0 else { return }
        for ghost in shown.ghosts { (ghost.element.renderObject as? Shown)?.slip += shown.shift }
    }

    func ghosts(_ shown: Shown) -> [Shown.Ghost] {
        guard !shown.ghosts.isEmpty else { return [] }
        shown.ghosts.removeAll { $0.until <= time }
        return shown.ghosts
    }

    func press(_ e: Element, _ shown: Shown, down: Bool) {
        let rest = Lanes(repeating: 1), goal = down ? Lanes(repeating: Double(e.style.pressScale)) : rest
        let last = shown.tracks.last { $0.target == .press }
        guard last.map({ $0.to != goal }) ?? down else { return }
        shown.play(Track(target: .press, from: down ? rest : Lanes(repeating: Double(e.style.pressScale)), to: goal, start: time, curve: Side.bounce(0.3), holds: down))
        shown.extra.scale = shown.value(.press, or: rest, at: time).x
        live = true
    }

    private func follow(_ e: Element, _ shown: Shown, _ look: Look, by shift: Double) {
        var before = shown.look
        shown.shift = shift
        guard look != before else { return }
        shown.look = look
        if shift != 0, look.frame.y != before.frame.y {
            shown.shift = 0
            before.frame.y += shift
            for i in shown.tracks.indices where shown.tracks[i].target == .part(.frame) {
                shown.tracks[i].from.y += shift
                shown.tracks[i].to.y += shift
            }
        }
        let s = e.style
        if e.kind == .toggle, !landing, look.tone.w != before.tone.w {
            shown.play(Track(target: .part(.tone), from: shown.value(.part(.tone), or: before.tone, at: time), to: look.tone, start: time, curve: .spring(response: 0.47, bounce: 0.3)))
            before.tone = look.tone
        }
        let own = s.animation > 0 && !landing ? s.animationCurve ?? Motions.timing("default", s.animation) : nil
        let shared = duration > 0 ? update : nil
        for part in Look.Part.allCases where look[part] != before[part] {
            let tint = part == .fill || part == .edge ? s.colorCurve : nil
            guard !landing, let curve = own ?? (part == .frame || explicit ? shared : nil) ?? tint else {
                shown.stop(.part(part))
                continue
            }
            shown.play(Track(target: .part(part), from: shown.value(.part(part), or: before[part], at: time), to: look[part], start: time, curve: curve))
        }
    }

    private static func scrolledIn(_ e: Element) -> Bool {
        var x = e, top = e.dirty.contains(.created), inserted = e.dirty.contains(.inserted)
        while let p = x.parent {
            if p.isLazy { return x.dirty.contains(.created) && !x.dirty.contains(.inserted) || top && !inserted }
            x = p
            if !x.kind.isTransparent { top = false }
            if x.dirty.contains(.inserted) { inserted = true }
        }
        return false
    }

    private func arrive(_ e: Element, _ shown: Shown, in host: Shown?) -> Bool {
        let s = e.style
        guard !matched.isEmpty, duration > 0 || s.animation > 0, let start = matched.take(s.matchedGeometry, in: host) else { return false }
        let curve = s.animationCurve ?? (s.animation == 0 ? Motions.timing("default", duration) : .spring(response: 0.5, bounce: 0))
        shown.play(Track(target: .part(.frame), from: start, to: shown.look.frame, start: time, curve: curve))
        return true
    }

    private func appear(_ e: Element, _ shown: Shown, in host: Shown?) {
        if let swap = host?.swap, swap.at == tick {
            for track in Side.swapIn(swap.name, host?.look.size ?? .zero, swap.curve, at: time) { shown.play(track) }
            return
        }
        var parent = e.parent
        while e.style.transition.isEmpty, let p = parent {
            if p.style.transition == "none" { return }
            if !p.kind.isTransparent { break }
            parent = p.parent
        }
        if e.style.transition.isEmpty {
            guard duration > 0, host?.born != tick else { return }
            shown.play(Track(target: .fade, from: Lanes(), to: Lanes(repeating: 1), start: time, curve: Motions.timing("easeOut", duration)))
            return
        }
        for track in Side(appearing: e.style.transition).appear(e, shown.look, update: duration, at: time) { shown.play(track) }
    }

    private func drawn(_ shown: Shown) -> Bool {
        if shown.tick == tick { return true }
        guard let host = shown.host else { return false }
        return shown.tick == (host.rest > 0 ? host.rest : host.tick) && drawn(host)
    }

    private func retire(_ root: Element) {
        let fade = Side.ownFade(root)
        func leave(_ e: Element) {
            guard let shown = e.renderObject as? Shown, !e.kind.isTransparent else { return e.children.forEach(leave) }
            guard shown.seen, drawn(shown), let host = shown.host, shown.now.tone.x > 0 else { return }
            var side: Side?, owner = e, x: Element? = e
            while side == nil, let p = x {
                (side, owner) = (Side(leaving: p.style.transition), p)
                x = p === root ? nil : p.parent
            }
            var tracks: [Track] = []
            if let swap = Side.swap(host.transition, host.pace) {
                host.swap = (tick + 1, swap.name, swap.curve)
                tracks = Side.swapOut(swap.name, host.look.size, swap.curve, at: time)
            } else if let side {
                tracks = side.leave(owner, shown, at: time)
            } else if fade != nil || duration > 0 {
                tracks = [Track(target: .fade, from: Lanes(repeating: shown.extra.opacity), to: Lanes(), start: time, curve: fade ?? Motions.timing("linear", duration), holds: true)]
            }
            guard let until = tracks.map(\.end).max() else { return }
            for track in tracks { shown.play(track) }
            host.ghosts.append(Shown.Ghost(element: e, order: shown.order, until: until, below: side?.below ?? false))
        }
        leave(root)
    }
}
