import CLoomHost
import Foundation
import LoomCore

final class Painter {
    let type: Typesetter
    let images: Images
    var palette: Palette { type.palette }
    var time = 0.0
    var hovered: Element? { didSet { follow(oldValue.flatMap { Self.stirs($0) ? $0 : nil }, hovered.flatMap { Self.stirs($0) ? $0 : nil }) } }
    var pressed: Element? { didSet { follow(oldValue, pressed) } }
    var field: Field?
    var selection: TextSelection? { didSet { follow(oldValue?.element, selection?.element) } }
    private var restless = false
    #if os(WASI) && !LOOM_RECORD
    private var recording: Strip?
    #endif
    let texts = FieldTexts()
    var art: ((String, Canvas, CGRect) -> Bool)?
    var scrolled: (element: Element, at: Double)?
    private var people = Memo(512, Person.init)
    private var shades = Memo(256) { ColorRef(string: $0) }
    var embed: ((String, Canvas, CGRect, Radii, Bool) -> Bool)?
    var tabs: Tabs?
    var stretch = Stretch()
    let motions: Motions
    private var reel = Reel()
    private var turn = 0
    private var wake: Double?
    var scale = 2.0 { didSet { if scale != oldValue { type.renew() } } }
    private var screen = CGSize.zero
    var window: CGSize?
    var inks: [UInt64: CGRect] = [:]
    private var glassy = false { didSet { if glassy != oldValue { type.renew() } } }
    #if os(WASI) && !LOOM_RECORD
    private var glasses: [Glass.Key: [Float]] = [:]
    #endif

    init(type: Typesetter, images: Images, motions: Motions = Motions()) {
        self.motions = motions
        self.type = type
        self.images = images
    }

    func play(_ name: String, at time: Double) { reel.play(name, at: time) }

    private func follow(_ old: Element?, _ new: Element?) {
        guard old !== new || old === selection?.element else { return }
        old?.touch()
        new?.touch()
    }

    func again(_ seconds: Double) { wake = min(wake ?? seconds, seconds) }

    func paint(_ root: Element, size: CGSize, background: Ink, on canvas: Canvas = Canvas()) -> Double? {
        wake = nil
        turn += 1
        screen = window ?? size
        #if os(WASI) && !LOOM_RECORD
        glassy = Glass.ready
        #endif
        let bounds = CGRect(origin: .zero, size: size)
        canvas.fill(bounds, background)
        motions.begin()
        draw(root, canvas, canvas.t.bounds(bounds), in: nil)
        motions.end()
        if motions.live { again(1.0 / 120) }
        if stretch.active(at: time) { again(1.0 / 60) }
        return wake
    }

    static func pose(_ e: Element) -> Affine {
        let s = e.style
        let frame = Affine.translation(Double(e.frame.minX), Double(e.frame.minY))
        let sx = Double(s.scale * s.scaleX) * (s.flipsForRightToLeft ? -1 : 1), sy = Double(s.scale * s.scaleY)
        guard sx != 1 || sy != 1 || s.rotation != 0 || s.offsetX != 0 || s.offsetY != 0 else { return frame }
        let place = Lanes(Double(e.frame.minX), Double(e.frame.minY), Double(e.frame.width), Double(e.frame.height))
        return Pivot.place(Pivot.of(e), place, rotation: Double(s.rotation), scale: (sx, sy), offset: (Double(s.offsetX), Double(s.offsetY)))
    }

    static func children(_ e: Element) -> [Element] {
        func shown(_ c: Element) -> Bool { !c.style.hidden && !c.style.maskContent && e.hostsChosenAlternative(c) }
        var children = e.children
        if !children.allSatisfy(shown) { children = children.filter(shown) }
        guard children.contains(where: { level($0) != 0 }) else { return children }
        return children.enumerated().map { (level($1), $0, $1) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    private static func level(_ e: Element) -> Double {
        var x = e
        while x.kind.isTransparent, x.children.count == 1 { x = x.children[0] }
        return x.style.zIndex
    }

    private func below(_ target: Element?, _ e: Element) -> Bool {
        var p: Element? = e
        while let x = p {
            if x === target { return target != nil }
            p = x.parent
        }
        return false
    }

    private func draw(_ e: Element, _ canvas: Canvas, _ visible: CGRect, in host: Shown?, ghost: Bool = false) {
        let s = e.style
        if s.hidden { return }
        if e.kind.isTransparent {
            for c in Self.children(e) { draw(c, canvas, visible, in: host, ghost: ghost) }
            return
        }
        if let host, !ghost, apart(e, canvas, visible, in: host) { return }
        paint(e, canvas, visible, in: host, ghost: ghost)
    }

    private func known(_ e: Element, in host: Shown?, ghost: Bool) -> (Shown, Ink?) {
        let s = e.style, ink = fillInk(e), size = e.frame.size
        let radii = e.kind == .circle ? Radii(Double(min(size.width, size.height) / 2)) : Radii(s, size)
        let look = Look(e, radii, fill: ink, edge: s.borderWidth > 0 ? palette.ink(s.borderColor, "separator") : nil)
        let shown = motions.show(e, look, in: host, ghost: ghost)
        if s.pressScale != 1 { motions.press(e, shown, down: pressed === e) }
        return (shown, ink)
    }

    private func paint(_ e: Element, _ canvas: Canvas, _ visible: CGRect, in host: Shown?, ghost: Bool) {
        let (shown, ink) = known(e, in: host, ghost: ghost)
        guard let host, !ghost, !host.ghosts.isEmpty else { return draw(e, shown, ink, canvas, visible) }
        for ghost in host.ghosts where ghost.below && ghost.order == shown.order { draw(ghost.element, canvas, visible, in: host, ghost: true) }
        draw(e, shown, ink, canvas, visible)
        for ghost in host.ghosts where !ghost.below && ghost.order == shown.order { draw(ghost.element, canvas, visible, in: host, ghost: true) }
    }

    private func draw(_ e: Element, _ shown: Shown, _ ink: Ink?, _ canvas: Canvas, _ visible: CGRect) {
        guard !shown.replaced else { return }
        let s = e.style
        var c = canvas
        if !c.rows { shown.forget() }
        c.alpha *= shown.now.tone.x * shown.extra.opacity
        if pressed === e, s.pressOpacity < 1 { c.alpha *= Double(s.pressOpacity) }
        guard c.alpha > 0.001 || canvas.alpha <= 0.001 || shown.animated || motions.awaiting else { return }
        c.t = shown.now.transform(shown.extra).then(canvas.t)
        c.trim = Trim(shown.now.trim)
        let bounds = CGRect(origin: .zero, size: shown.now.size)
        let area = c.t.bounds(bounds)
        let scrolls = e.kind.isScroll
        let clips = (s.clip || scrolls) && s.shadow == 0 && s.pathData.isEmpty
        shown.seen = area.insetBy(dx: -60, dy: -60).intersects(visible)
        if (clips || e.children.isEmpty) && !shown.seen { return }
        if c.rows, kept(e, shown, c, area, visible, { self.draw(e, shown, ink, $0, bounds, area, $1) }) { return }
        draw(e, shown, ink, c, bounds, area, visible)
    }

    private func draw(_ e: Element, _ shown: Shown, _ ink: Ink?, _ c: Canvas, _ bounds: CGRect, _ area: CGRect, _ visible: CGRect) {
        let cover = Self.mask(e), mask = e.style.mask
        guard cover != nil || Stencil.known(mask) else { return inside(e, shown, ink, c, bounds, visible) }
        if cover == nil, Stencil.plain(e), shown.now.radii.isZero, let fill = shown.animated ? Look.ink(shown.now.fill) : ink, stencil(mask, c, fill, bounds, within: true) { return }
        c.masked(cover.map { area.union(c.t.bounds($0.frame)) } ?? area) { inside(e, shown, ink, $0, bounds, visible) } by: { over in
            if let cover { draw(cover, over, visible, in: shown) } else { stencil(mask, over, Ink(0, 0, 0, 1), bounds, within: false) }
        }
    }

    private func pixel(_ length: Double) -> Double { (length * scale).rounded() / scale }

    #if os(WASI) && !LOOM_RECORD
    private func kept(_ e: Element, _ shown: Shown, _ c: Canvas, _ area: CGRect, _ visible: CGRect, _ body: (Canvas, CGRect) -> Void) -> Bool {
        guard shown.still, !e.children.isEmpty, Kept.takes(c), area.height <= max(visible.height, 400) else {
            shown.forget()
            return false
        }
        if let kept = shown.kept, !e.touched, kept.serves(shown.now, c, type.epoch) {
            kept.lay(c)
            motions.rest(shown)
            return true
        }
        shown.forget()
        guard shown.patience == 0 else {
            shown.patience -= 1
            return false
        }
        guard Kept.suits(e, but: tabs?.group) else {
            shown.patience = 60
            return false
        }
        let (busy, next) = (restless, wake)
        (restless, wake) = (false, nil)
        shown.kept = Kept.record(shown.now, c, type.epoch) { canvas in
            var canvas = canvas
            canvas.rows = false
            let everywhere = CGRect(x: -1e6, y: -1e6, width: 2e6, height: 2e6)
            return motions.calm { body(canvas, everywhere) } && !restless && wake == nil
        }
        if shown.kept == nil { shown.patience = 12 } else { shown.reach = e.settle().offsetBy(dx: -e.frame.minX, dy: -e.frame.minY) }
        (restless, wake) = (busy || shown.kept == nil, next.map { min($0, wake ?? $0) } ?? wake)
        return true
    }

    private func strip(_ e: Element, _ shown: Shown, _ c: Canvas, _ area: CGRect, _ seen: CGRect, _ body: (CGRect) -> Void) -> Bool {
        let top = pixel(Double(e.scrollOffset.y) + stretch.offset(e, at: time)), origin = c.t.ty - top
        guard e.kind == .scroll, let scrolled, scrolled.element === e, time - scrolled.at < 2, Kept.takes(c), !seen.isEmpty,
              abs(pixel(c.t.tx) - c.t.tx) < 1e-3, abs(pixel(c.t.ty) - c.t.ty) < 1e-3, shown.stripless == 0 else {
            shown.strip = nil
            shown.stripless = max(0, shown.stripless - 1)
            return false
        }
        let strip = shown.strip ?? Strip(), place = Strip.Place(width: Double(area.width), height: Double(area.height), alpha: c.alpha, epoch: type.epoch)
        shown.strip = strip
        strip.move(to: top)
        func lay() {
            strip.lay(x: c.t.tx, y: origin, height: place.height) { piece in
                switch piece {
                case let .glass(look, frame): _ = glass(look, frame)
                case let .lens(lift, frame): lens(lift, frame)
                case let .picture(id, rect, whole, radii, tint, canvas):
                    _ = canvas.image(id, rect, picture: whole, radii, time: time, tint: tint)
                    again(1.0 / 60)
                case let .live(e, host, canvas, frame):
                    if frame.intersects(seen) { alive(e, canvas, seen, in: host) }
                }
            }
        }
        if !e.touched, strip.serves(top, place) {
            lay()
            shown.penalty = 60
            motions.rest(shown)
            return true
        }
        let (busy, next) = (restless, wake), range = strip.cover(place, of: Double(e.contentSize.height))
        (restless, wake, recording) = (false, nil, strip)
        let clean = strip.record(place, range, x: c.t.tx, y: origin) {
            motions.calm { body(CGRect(x: Double(area.minX), y: origin + range.lowerBound, width: place.width, height: range.upperBound - range.lowerBound)) } && !restless && wake == nil
        }
        recording = nil
        (restless, wake) = (busy || restless, next.map { min($0, wake ?? $0) } ?? wake)
        guard let clean else {
            shown.strip = nil
            return false
        }
        e.quiet()
        lay()
        if !clean {
            (shown.strip, shown.stripless, shown.penalty) = (nil, shown.penalty, min(3600, shown.penalty * 2))
            again(1.0 / 60)
        }
        return true
    }

    private func moves(_ body: () -> Void) -> Bool {
        let (busy, next) = (restless, wake)
        (restless, wake) = (false, nil)
        let calm = motions.calm(body) && !restless && wake == nil
        (restless, wake) = (busy || restless, next.map { min($0, wake ?? $0) } ?? wake)
        return !calm
    }

    private func apart(_ e: Element, _ canvas: Canvas, _ visible: CGRect, in host: Shown) -> Bool {
        guard let recording else { return false }
        if let shown = e.renderObject as? Shown, shown.lively {
            let area = Self.pose(e).then(canvas.t).bounds(CGRect(origin: .zero, size: e.frame.size)).insetBy(dx: -4, dy: -4)
            if recording.takes(.live(e, host, canvas, area)) {
                motions.aside { motions.rest(known(e, in: host, ghost: false).0) }
                var holder: Shown? = host
                while let x = holder, x.strip == nil {
                    x.patience = 60
                    holder = x.host
                }
                return true
            }
        }
        let found = recording.moving
        if moves({ paint(e, canvas, visible, in: host, ghost: false) }), recording.moving == found, let shown = e.renderObject as? Shown {
            shown.lively = true
            recording.moving += 1
        }
        return true
    }

    private func alive(_ e: Element, _ canvas: Canvas, _ visible: CGRect, in host: Shown) {
        guard let shown = e.renderObject as? Shown else { return }
        motions.alone(shown, in: host) { shown.lively = moves { paint(e, canvas, visible, in: host, ghost: false) } }
    }

    private func held(_ id: UInt32, _ rect: CGRect, _ whole: CGRect, _ radii: Radii, _ tint: Ink?, _ c: Canvas) -> Bool {
        guard let recording, loom_image_state(id) == 1, loom_image_duration(id) > 0 else { return false }
        return recording.takes(.picture(id, rect, whole, radii, tint, c))
    }
    #else
    private func strip(_: Element, _: Shown, _: Canvas, _: CGRect, _: CGRect, _: (CGRect) -> Void) -> Bool { false }
    private func held(_: UInt32, _: CGRect, _: CGRect, _: Radii, _: Ink?, _: Canvas) -> Bool { false }
    private func apart(_: Element, _: Canvas, _: CGRect, in _: Shown) -> Bool { false }
    private func kept(_: Element, _: Shown, _: Canvas, _: CGRect, _: CGRect, _: (Canvas, CGRect) -> Void) -> Bool { false }
    #endif

    private func inside(_ e: Element, _ shown: Shown, _ ink: Ink?, _ c: Canvas, _ bounds: CGRect, _ visible: CGRect) {
        let s = e.style, area = c.t.bounds(bounds), scrolls = e.kind.isScroll
        let clips = (s.clip || scrolls) && s.shadow == 0 && s.pathData.isEmpty
        let radii = shown.now.radii
        box(e, shown, shown.animated ? Look.ink(shown.now.fill) : ink, c, bounds, radii)
        if let tabs, tabs.group === e {
            if !glassy { tabs.draw(c, palette, at: time) }
            if tabs.moving(at: time) { again(1.0 / 60) }
        }
        defer { if glassy, let tabs, tabs.group === e { lens(tabs.pill(at: time), c) } }
        content(e, shown, c, bounds, radii, visible)
        if scrolls {
            restless = true
            shown.roll = (pixel(Double(e.scrollOffset.x)), pixel(Double(e.scrollOffset.y) + stretch.offset(e, at: time)))
            motions.scroll(e, shown)
        }
        let ghosts = motions.ghosts(shown)
        guard !e.children.isEmpty || !ghosts.isEmpty else { return }
        func descend(_ c: Canvas, _ visible: CGRect) {
            var inner = c
            inner.trim = nil
            if scrolls { inner.t = Affine.translation(-shown.roll.x, -shown.roll.y).then(c.t) }
            inner.rows = scrolls || c.rows
            for child in Self.children(e) { draw(child, inner, visible, in: shown) }
            for ghost in ghosts where ghost.order >= shown.next { draw(ghost.element, inner, visible, in: shown, ghost: true) }
        }
        if clips {
            c.clipping(bounds, radii) { inner in
                let seen = visible.intersection(area)
                guard !(ghosts.isEmpty && strip(e, shown, inner, area, seen, { descend(inner, $0) })) else { return }
                descend(inner, seen)
            }
            if scrolls { scroller(e, c, bounds) }
        } else {
            descend(c, visible)
        }
    }

    private func fillInk(_ e: Element) -> Ink? {
        let s = e.style
        if pressed === e, let press = s.pressColor { return palette.ink(press, "highlight") }
        if let hovered, let hover = s.hoverColor, !s.disabled, below(e, hovered), let ink = palette.ink(hover) { return ink }
        switch e.kind {
        case .circle, .rect: return palette.ink(s.background ?? s.foreground)
        case .textField: return palette.ink(s.background, "surface")
        case .searchField: return palette.ink(s.background, "searchField")
        case .divider, .slider, .progress, .radialProgress, .toggle, .segments, .stepSlider: return nil
        default: return palette.ink(s.background)
        }
    }

    private func box(_ e: Element, _ shown: Shown, _ ink: Ink?, _ c: Canvas, _ bounds: CGRect, _ radii: Radii) {
        let s = e.style
        var radii = radii
        if e.kind == .textField, radii.isZero { radii = Radii(6).clamped(bounds.size) }
        if e.kind == .searchField, radii.isZero { radii = Radii(Double(bounds.height) / 2) }
        if case let .record(r) = s.shadowStyle {
            let radius = r["radius"]?.asDouble ?? 6
            let ink = palette.ink(r["color"].flatMap { ColorRef($0) }, "black").faded(r["opacity"]?.asDouble ?? 0.18)
            c.shadow(bounds, radius: radii.tl, dx: r["x"]?.asDouble ?? 0, dy: r["y"]?.asDouble ?? radius / 3, blur: radius, ink)
        } else if s.shadow > 0 {
            c.shadow(bounds, radius: radii.tl, dx: 0, dy: Double(s.shadow) / 3, blur: Double(s.shadow), Ink(0, 0, 0, 0.18))
        }
        if !s.pathData.isEmpty {
            path(e, c, bounds)
            return
        }
        if wallpaper(s.gradient, c, bounds) { return }
        let gradient = Self.gradient(s.gradient, bounds, palette)
        #if os(Android)
        if let gradient, let tint = gradient.stops.first?.ink, gradient.stops.allSatisfy({ $0.ink == tint }),
           let parent = e.parent, parent.style.mask.asString == "content", parent.children.count == 2,
           let mask = parent.children.first(where: { $0.style.maskContent }) {
            var names = Set<String>()
            mask.forEachDescendant { child in
                if !child.style.hidden, !child.style.image.isEmpty { names.insert(child.style.image) }
            }
            if names.count == 1, let name = names.first, case let .vector(vector, _)? = images.art(name) {
                c.vector(vector, bounds, current: tint, tint: tint)
                return
            }
        }
        #endif
        let ink = gradient == nil ? ink : nil
        let backdrop = e.kind == .segments ? Segments.glass(s.backdrop) : s.backdrop
        if backdrop != .null { surface(backdrop, c, bounds, radii) }
        if let ink, let mask = s.mask.fields, let name = mask["image"]?.asString, let id = images.picture(name) {
            let scale = max(1, mask["assetScale"]?.asDouble ?? 1)
            slices(id, CGSize(width: Double(loom_image_width(id)) / scale, height: Double(loom_image_height(id)) / scale), mask["slice"]?.asString ?? "", c, bounds, ink)
            return
        }
        if let ink, let name = s.mask.fields?["image"]?.asString, case let .vector(vector, _)? = images.art(name) {
            c.vector(vector, Self.placed(images.size(name) ?? vector.size, in: bounds, mode: "center"), current: ink, tint: ink)
            return
        }
        let sides = s.borderSides.fields
        let border = sides == nil && e.kind != .segments ? shown.now.tone.z : 0
        c.fill(bounds, radii, ink, gradient: gradient, border: border, borderInk: border > 0 ? shown.animated ? Look.ink(shown.now.edge) ?? .clear : palette.ink(s.borderColor, "separator") : .clear)
        guard let sides else { return }
        let line = palette.ink(s.borderColor, "separator")
        func side(_ name: String) -> CGFloat { CGFloat(max(0, sides[name]?.asDouble ?? 0)) }
        c.fill(CGRect(x: 0, y: 0, width: bounds.width, height: side("top")), line)
        c.fill(CGRect(x: 0, y: bounds.height - side("bottom"), width: bounds.width, height: side("bottom")), line)
        c.fill(CGRect(x: 0, y: 0, width: side("leading"), height: bounds.height), line)
        c.fill(CGRect(x: bounds.width - side("trailing"), y: 0, width: side("trailing"), height: bounds.height), line)
    }

    private func surface(_ value: Value, _ c: Canvas, _ bounds: CGRect, _ own: Radii) {
        let fields = value.fields ?? [:]
        if fields["material"]?.text == "variableBlur" { return }
        var radii = own
        if radii.isZero, let radius = (fields["radius"] ?? fields["cornerRadius"])?.asDouble { radii = Radii(radius).clamped(bounds.size) }
        guard value.asString == "glass" || fields["material"]?.text == "glass" || fields["tint"] != nil else {
            c.fill(bounds, radii, palette.ink(.token("elevatedBackground"), "card").faded(0.9))
            return
        }
        let look = fields["appearance"]?.text
        let dark = look == "dark" || (look != "light" && palette.isDark)
        let alpha = fields["tintAlpha"]?.asDouble
        let tint: Ink
        if let parts = fields["tint"]?.asList?.compactMap(\.asDouble), parts.count >= 3 {
            tint = Ink(parts[0], parts[1], parts[2], parts.count > 3 ? parts[3] : 1)
        } else if let named = fields["tint"], named != .null {
            tint = palette.ink(ColorRef(named), "card")
        } else {
            tint = palette.ink(.token("card"), "card").opaque(0.3)
        }
        let coat = alpha.map(tint.opaque) ?? tint
        if glassy, fields["look"]?.text != "baked", glass(c, bounds, radius: radii.tl, dark: dark, clear: fields["style"]?.text == "clear", tint: fields["tint"] == nil || fields["tint"] == .null ? nil : coat) { return }
        let base = dark ? Ink(0.17, 0.17, 0.18) : Ink(1, 1, 1)
        let border = fields["border"]?.isTruthy ?? true
        if fields["shadow"]?.isTruthy ?? true { c.shadow(bounds, radius: radii.tl, dx: 0, dy: 1, blur: 6, Ink(0, 0, 0, 0.12)) }
        c.fill(bounds, radii, base.mixed(coat.opaque(1), coat.a).opaque(dark ? 0.94 : 0.97), border: border ? 0.5 : 0, borderInk: dark ? Ink(1, 1, 1, 0.12) : Ink(0, 0, 0, 0.06))
    }

    #if os(WASI) && !LOOM_RECORD
    private func glass(_ c: Canvas, _ bounds: CGRect, radius: Double, dark: Bool, clear: Bool, tint: Ink?) -> Bool {
        guard c.alpha > 0.001 else { return true }
        let area = c.t.bounds(bounds), look = Glass.Look(dark: dark, clear: clear, tint: tint.map { [Double($0.r), Double($0.g), Double($0.b), Double($0.a)] }, radius: radius * c.t.magnitude, opacity: c.alpha)
        if let recording, recording.takes(.glass(look, area)) { return true }
        restless = true
        return glass(look, area)
    }

    private func glass(_ look: Glass.Look, _ area: CGRect) -> Bool {
        let key = Glass.Key(look: look, frame: [area.minX, area.minY, area.width, area.height].map { Double($0) }, screen: [Double(screen.width), Double(screen.height)], scale: scale)
        if let known = glasses[key] { return Glass.paint(known) }
        guard let made = Glass.values(key) else { return false }
        if glasses.count >= 16 { glasses = [:] }
        glasses[key] = made
        return Glass.paint(made)
    }

    private func wallpaper(_ value: Value, _ c: Canvas, _ bounds: CGRect) -> Bool {
        guard case let .record(g) = value, g["type"]?.asString == "wallpaper", let colors = g["colors"]?.asList, !colors.isEmpty, colors.count <= 8 else { return false }
        let inks = colors.map { String(palette.ink(ColorRef($0), "background").packed) }.joined(separator: ",")
        let area = c.t.bounds(bounds), dark = g["invert"]?.isTruthy ?? false
        let look = [inks, g["pattern"]?.asString ?? "", String(g["intensity"]?.asDouble ?? 50), dark ? "dark" : ""].joined(separator: "\n")
        loom_web_wallpaper(look, Float(area.minX), Float(area.minY), Float(area.width), Float(area.height), Float(g["phase"]?.asDouble ?? 0))
        return true
    }

    private func lens(_ pill: Tabs.Pill, _ c: Canvas) {
        let area = c.t.bounds(pill.rect)
        if let recording, recording.takes(.lens(pill.lift, area)) { return }
        lens(pill.lift, area)
    }

    private func lens(_ lift: Double, _ area: CGRect) {
        guard let made = Glass.lens([area.minX, area.minY, area.width, area.height].map { Double($0) }, lift: lift, dark: palette.isDark, screen: [Double(screen.width), Double(screen.height)], scale: scale) else { return }
        _ = Glass.paint(made)
    }
    #else
    private func glass(_: Canvas, _: CGRect, radius _: Double, dark _: Bool, clear _: Bool, tint _: Ink?) -> Bool { false }
    private func wallpaper(_: Value, _: Canvas, _: CGRect) -> Bool { false }
    private func lens(_: Tabs.Pill, _: Canvas) {}
    #endif

    static func gradient(_ value: Value, _ bounds: CGRect, _ palette: Palette) -> Gradient? {
        guard case let .record(g) = value, case let .list(items)? = g["colors"], !items.isEmpty else { return nil }
        var inks = items.map { palette.ink(ColorRef($0), "clear") }
        if inks.count == 1 { inks.append(inks[0]) }
        for i in inks.indices where inks[i].a == 0 {
            let near = inks.indices.contains(i - 1) && inks[i - 1].a > 0 ? inks[i - 1] : inks.indices.contains(i + 1) ? inks[i + 1] : inks[i]
            inks[i] = near.opaque(0)
        }
        var places = (g["stops"] ?? g["locations"])?.asList?.compactMap(\.asDouble) ?? []
        if places.count != inks.count { places = inks.indices.map { Double($0) / Double(inks.count - 1) } }
        func point(_ name: String) -> CGPoint? {
            guard let xy = g[name]?.asList, xy.count == 2, let x = xy[0].asDouble, let y = xy[1].asDouble else { return nil }
            return CGPoint(x: x * Double(bounds.width), y: y * Double(bounds.height))
        }
        let w = Double(bounds.width), h = Double(bounds.height)
        if g["type"]?.asString == "radial" {
            let center = point("start") ?? CGPoint(x: w / 2, y: h / 2), end = point("end") ?? CGPoint(x: w, y: h)
            return Gradient(stops: zip(places, inks).map { ($0, $1) }, angle: 0, radial: (center, CGSize(width: abs(end.x - center.x), height: abs(end.y - center.y))))
        }
        var from = point("start"), to = point("end")
        if from == nil || to == nil {
            let angle = (g["angle"]?.asDouble ?? 90) * .pi / 180
            from = CGPoint(x: (0.5 - cos(angle) / 2) * w, y: (0.5 - sin(angle) / 2) * h)
            to = CGPoint(x: (0.5 + cos(angle) / 2) * w, y: (0.5 + sin(angle) / 2) * h)
        }
        guard let from, let to else { return nil }
        let dx = Double(to.x - from.x), dy = Double(to.y - from.y), length = hypot(dx, dy)
        guard length > 0 else { return Gradient(stops: [(0, inks[inks.count - 1]), (1, inks[inks.count - 1])], angle: 180) }
        let ux = dx / length, uy = dy / length, span = max(0.001, abs(ux) * w + abs(uy) * h)
        let offset = Double(from.x) * ux + Double(from.y) * uy - (w / 2 * ux + h / 2 * uy - span / 2)
        return Gradient(stops: zip(places, inks).map { ((offset + $0 * length) / span, $1) }, angle: atan2(dy, dx) * 180 / .pi + 90)
    }

    private func path(_ e: Element, _ c: Canvas, _ bounds: CGRect) {
        let s = e.style
        guard let vector = images.path(s.pathData), let node = vector.content.nodes.first(where: { !$0.group && $0.verbCount > 0 }), let box = vector.content.box(node) else { return }
        var inner = c
        if s.contentMode != "original", box.width > 0 || box.height > 0 {
            let k = min(box.width > 0 ? Double(bounds.width / box.width) : .infinity, box.height > 0 ? Double(bounds.height / box.height) : .infinity)
            let dx = (Double(bounds.width) - Double(box.width) * k) / 2, dy = (Double(bounds.height) - Double(box.height) * k) / 2
            inner.t = Affine.translation(-Double(box.minX), -Double(box.minY)).then(.scale(k, k)).then(.translation(dx, dy)).then(c.t)
        }
        if let ink = palette.ink(s.background ?? s.foreground) {
            loom_path_begin()
            inner.trace(vector.content, node)
            loom_path_fill(ink.faded(c.alpha).packed, s.fillRule == "evenOdd")
        }
        guard s.borderWidth > 0 else { return }
        loom_path_begin()
        inner.outline(vector.content, node)
        let dash = s.dash.asList ?? s.dash.fields?["pattern"]?.asList ?? []
        for length in dash.compactMap(\.asDouble) { loom_path_dash(Float(length * c.t.magnitude)) }
        loom_path_stroke(palette.ink(s.borderColor, "separator").faded(c.alpha).packed, Float(Double(s.borderWidth) * c.t.magnitude), Stencil.end(s.lineCap), Stencil.end(s.lineJoin))
    }

    private func content(_ e: Element, _ shown: Shown, _ c: Canvas, _ bounds: CGRect, _ radii: Radii, _ visible: CGRect) {
        let s = e.style
        let bounds = e.kind == .text ? CGRect(origin: .zero, size: e.frame.size) : bounds
        let inner = CGRect(x: s.padding.leading, y: s.padding.top, width: max(0, bounds.width - s.padding.horizontal), height: max(0, bounds.height - s.padding.top - s.padding.bottom))
        switch e.kind {
        case .text: text(e, shown, c, inner)
        case .image where !s.checkmark.isEmpty: tick(e, shown, c, inner)
        case .image: image(e, s.image, c, inner, s.clip ? radii : Radii())
        case .svg:
            if let vector = s.vector { cropped(vector, c, bounds, inner, s.clip ? radii : Radii()) { $0.vector(vector, inner, current: palette.ink(e.effectiveForeground, "text"), tint: palette.ink(s.tint)) } }
        case .media: media(e, c, inner, radii, visible)
        case .divider: divider(e, c, inner)
        case .toggle: toggle(e, shown.now.tone.w, c, bounds)
        case .segments:
            restless = true
            segments(e, shown, c)
        case .slider, .stepSlider: slider(e, c, inner)
        case .progress: progress(e, c, inner)
        case .spinner, .infiniteProgress: spinner(e, c, inner)
        case .pieChart: pie(e, shown, c, inner)
        case .voiceBlob: blob(e, shown, c, inner)
        case .radialProgress: dial(e, shown, c, inner)
        case .fireTimer: ring(e, c, inner)
        case .waveform: waveform(e, c, inner)
        case .storyRing: stories(e, c, bounds)
        case .tokenField:
            tokens(e, shown, c, bounds)
            input(e, c, bounds)
        case .textField, .searchField:
            restless = true
            input(e, c, bounds)
        case .codeField: code(e, c)
        case .chart, .chartPreview, .chartLegend, .colorPicker, .timePicker, .keyEntry, .glassWave, .scene3D, .particles:
            Log.note("no drawing for kind \(e.kind.rawValue)")
        default: break
        }
    }

    private func text(_ e: Element, _ shown: Shown, _ c: Canvas, _ inner: CGRect) {
        let s = e.style
        let content = type.content(e)
        let block = type.block(e, content: content, width: inner.width)
        let y = Double(inner.minY) + max(0, Double((inner.height - block.size.height) / 2).rounded()), x = Double(inner.minX)
        if let selection, selection.element === e {
            for rect in type.placed(e).rects(selection.range) { c.fill(rect, palette.selection) }
        }
        var dy = 0.0, faded = c
        if let change = motions.words(e, shown, block, content) {
            let height = Double(e.frame.height)
            var leaving = c
            if change.dy == 0 { (leaving.alpha, faded.alpha) = (c.alpha * (1 - change.at), c.alpha * change.at) } else { dy = change.dy * height * (1 - change.at) }
            let top = Double(inner.minY) + max(0, ((Double(inner.height) - Double(change.old.size.height)) / 2).rounded())
            leaving.text(change.old, x: x, y: top - change.dy * height * change.at, width: Double(inner.width), align: s.textAlign, tint: content.tint)
        }
        faded.text(block, x: x, y: y + dy, width: Double(inner.width), align: s.textAlign, tint: content.tint)
        for mark in content.marks {
            guard let name = mark.image, let rect = block.rects(mark.start, mark.end).first else { continue }
            let side = min(rect.width, rect.height * 1.25)
            image(e, name, c, CGRect(x: CGFloat(x) + rect.minX, y: CGFloat(y) + rect.midY - side / 2, width: rect.width, height: side), Radii())
        }
    }

    func image(_ e: Element, _ name: String, _ c: Canvas, _ rect: CGRect, _ radii: Radii) {
        let s = e.style
        var name = name, tint = palette.ink(s.tint)
        if s.hasStateContent {
            if pressed != nil, below(pressed, e) {
                if !s.pressImage.isEmpty { name = s.pressImage }
                tint = palette.ink(s.pressTint) ?? tint
            } else if let target = target(e), let hovered, below(target, hovered) {
                if !s.hoverImage.isEmpty { name = s.hoverImage }
                tint = palette.ink(s.hoverTint) ?? tint
            }
        }
        guard !name.isEmpty, rect.width > 0, rect.height > 0 else { return }
        if art?(name, c, rect) == true {
            restless = true
            return
        }
        if document(name, c, rect) { return }
        switch images.art(name) {
        case let .vector(vector, icon)?:
            var c = c
            var placed = Self.placed(images.size(name) ?? vector.size, in: rect, mode: s.contentMode)
            if let base = icon.base {
                let k = placed.width / CGFloat(base.side), plate = placed.insetBy(dx: k * CGFloat(base.inset), dy: k * CGFloat(base.inset))
                let radius = base.shape == "circle" ? Double(plate.width) / 2 : base.shape == "round" ? Double(k) * 5 : 0
                c.fill(plate, Radii(radius), palette.ink(base.color))
                placed = CGRect(x: placed.midX - vector.size.width * k / 2, y: placed.midY - vector.size.height * k / 2, width: vector.size.width * k, height: vector.size.height * k)
            }
            if icon.flip == true || icon.mirror == true {
                let x = Double(placed.midX), y = Double(placed.midY)
                c.t = Affine.translation(-x, -y).then(.scale(icon.mirror == true ? -1 : 1, icon.flip == true ? -1 : 1)).then(.translation(x, y)).then(c.t)
            }
            c.vector(vector, placed, current: palette.ink(e.effectiveForeground, "text"), tint: tint ?? icon.tint.flatMap { shades($0) }.map { palette.ink($0, "text") })
        case let .bitmap(id, scale)?:
            let size = CGSize(width: Double(loom_image_width(id)) / scale, height: Double(loom_image_height(id)) / scale)
            if s.contentMode.hasPrefix("slice") || s.contentMode.hasPrefix("nine"), size.width > 0 {
                slices(id, size, s.contentMode, c, rect, tint)
            } else {
                let whole = Self.placed(size, in: rect, mode: s.contentMode)
                if held(id, rect, whole, radii, tint, c) { return }
                if !c.image(id, rect, picture: whole, radii, time: time, tint: tint) { placeholder(name, c, rect, radii) }
            }
            if loom_image_duration(id) > 0 { again(1.0 / 60) }
        case nil: placeholder(name, c, rect, radii)
        }
    }

    static func stirs(_ e: Element) -> Bool {
        func changes(_ x: Element) -> Bool { x.style.hasStateContent || x.children.contains(where: changes) }
        var p: Element? = e
        while let x = p {
            if x.style.hoverColor != nil || (x.kind == .button || x.style.onTap != nil) && changes(x) { return true }
            p = x.parent
        }
        return false
    }

    private func target(_ e: Element) -> Element? {
        var p: Element? = e
        while let x = p {
            if x.kind == .button || x.style.onTap != nil { return x }
            p = x.parent
        }
        return nil
    }

    private static func placed(_ size: CGSize, in rect: CGRect, mode: String) -> CGRect {
        guard size.width > 0, size.height > 0, mode != "stretch" else { return rect }
        let fit = min(rect.width / size.width, rect.height / size.height), fill = max(rect.width / size.width, rect.height / size.height)
        let k = mode == "fill" ? fill : mode == "center" || mode == "original" ? 1 : fit
        return CGRect(x: rect.midX - size.width * k / 2, y: rect.midY - size.height * k / 2, width: size.width * k, height: size.height * k)
    }

    private func slices(_ id: UInt32, _ size: CGSize, _ mode: String, _ c: Canvas, _ rect: CGRect, _ tint: Ink?) {
        let v = mode.drop { !$0.isNumber }.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }.map { CGFloat($0) }
        let insets = v.count == 4 ? v : v.count == 2 ? [v[0], v[1], v[0], v[1]] : Array(repeating: v.first ?? 0, count: 4)
        let left = min(insets[1], size.width), right = min(insets[3], size.width - left), top = min(insets[0], size.height), bottom = min(insets[2], size.height - top)
        let sx = [0, left, size.width - right, size.width], sy = [0, top, size.height - bottom, size.height]
        let dx = [rect.minX, rect.minX + left, rect.maxX - right, rect.maxX], dy = [rect.minY, rect.minY + top, rect.maxY - bottom, rect.maxY]
        for row in 0..<3 {
            for column in 0..<3 {
                let w = sx[column + 1] - sx[column], h = sy[row + 1] - sy[row]
                let part = CGRect(x: dx[column], y: dy[row], width: dx[column + 1] - dx[column], height: dy[row + 1] - dy[row])
                guard w > 0, h > 0, part.width > 0, part.height > 0 else { continue }
                let kx = part.width / w, ky = part.height / h
                let picture = CGRect(x: part.minX - sx[column] * kx, y: part.minY - sy[row] * ky, width: size.width * kx, height: size.height * ky)
                _ = c.image(id, part, picture: picture, Radii(), time: time, tint: tint)
            }
        }
    }

    private static let pairs: [(UInt32, UInt32)] = [(0xff885e, 0xff516a), (0xffcd6a, 0xffa85c), (0x82b1ff, 0x665fff), (0xa0de7e, 0x54cb68), (0x53edd6, 0x28c9b7), (0x72d5fd, 0x2a9ef1), (0xe0a2f3, 0xd669ed)]

    static func after(_ key: String, _ parts: [Substring]) -> Substring? {
        parts.indices.dropFirst(2).first { parts[$0] == key && $0 + 1 < parts.count }.map { parts[$0 + 1] }
    }

    static func tone(_ name: String) -> Int {
        let parts = name.split(separator: ":"), known = parts.count > 1 && (parts[0] == "avatar" || parts[0] == "peer")
        let person = after("like", parts) ?? (parts.count > 1 ? parts[1] : "")
        let hash = (known ? "avatar:" + String(person) : name).unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        return Int(hash % UInt32(pairs.count))
    }

    private func placeholder(_ name: String, _ c: Canvas, _ rect: CGRect, _ radii: Radii) {
        guard name.contains("avatar") || name.contains("photo") || name.contains("peer") else {
            if name.hasPrefix("icon.") { return }
            c.fill(rect, radii, palette.ink(.token("track"), "track").faded(0.6))
            return
        }
        let person = people(name), pair = Self.pairs[person.tone]
        let round = abs(rect.width - rect.height) < 1 && radii.isZero ? Radii(Double(rect.width) / 2) : radii
        c.fill(rect, round, nil, gradient: Gradient(stops: [(0, Ink(rgb: pair.0)), (1, Ink(rgb: pair.1))], angle: 180))
        guard !person.initials.isEmpty else { return }
        let size = person.letters ?? (Double(rect.height) * 0.42).rounded()
        let block = type.line(person.initials, Face(family: Palette.rounded, size: size, weight: 600), Ink(1, 1, 1))
        c.text(block, x: Double(rect.minX), y: Double(rect.midY) - Double(block.size.height) / 2, width: Double(rect.width), align: .center)
    }

    static func source(_ e: Element) -> String { e.style.image.isEmpty ? e.style.text : e.style.image }

    private func media(_ e: Element, _ c: Canvas, _ rect: CGRect, _ radii: Radii, _ visible: CGRect) {
        let name = Self.source(e)
        if embed?(name, c, CGRect(origin: rect.origin, size: CGSize(width: max(0, e.frame.width - e.style.padding.horizontal), height: max(0, e.frame.height - e.style.padding.top - e.style.padding.bottom))), radii, c.t.bounds(rect).intersects(visible)) == true || art?(name, c, rect) == true {
            var holder: Element? = e
            while let x = holder {
                (x.renderObject as? Shown)?.hosts = true
                holder = x.parent
            }
            restless = true
            return
        }
        guard let id = images.picture(name) else {
            if name.hasPrefix("chat-reaction-emoji:") {
                let block = type.line(String(name.dropFirst(20)), Face(family: Palette.system, size: Double(rect.height) * 0.86, weight: 400), Ink(0, 0, 0))
                c.text(block, x: Double(rect.midX) - Double(block.size.width) / 2, y: Double(rect.midY) - Double(block.size.height) / 2, width: Double(block.size.width), align: .start)
                return
            }
            if case .vector? = images.art(name) { return image(e, name, c, rect, radii) }
            Log.missing("media", name)
            placeholder(name, c, rect, radii)
            return
        }
        let size = CGSize(width: Double(loom_image_width(id)), height: Double(loom_image_height(id)))
        let length = Double(loom_image_duration(id)), moment = reel.moment(name, lasting: length, at: time, turn: turn)
        let tint = name.hasPrefix("sticker:") ? nil : palette.ink(e.style.tint) ?? (name.contains(".lottie:") || name.hasPrefix("lottie:") ? palette.ink(e.style.foreground) : nil)
        if !c.image(id, rect, picture: Self.placed(size, in: rect, mode: e.style.contentMode.isEmpty ? "fill" : e.style.contentMode), radii, time: moment ?? max(0, length - 0.001), tint: tint) {
            placeholder(name, c, rect, radii)
        }
        if moment != nil { again(1.0 / 60) }
    }

    private func divider(_ e: Element, _ c: Canvas, _ slot: CGRect) {
        let ink = palette.ink(e.style.foreground ?? e.style.background, "separator")
        let hair: CGFloat = 0.5
        if e.layoutParentKind == .hstack {
            c.fill(CGRect(x: slot.minX, y: slot.minY, width: min(slot.width, max(hair, slot.width >= 1 && e.style.width != nil ? slot.width : hair)), height: slot.height), ink)
        } else {
            let height = e.style.height ?? hair
            c.fill(CGRect(x: slot.minX, y: slot.maxY - min(slot.height, height), width: slot.width, height: min(slot.height, height)), ink)
        }
    }

    private func toggle(_ e: Element, _ value: Double, _ c: Canvas, _ bounds: CGRect) {
        let on = max(0, min(1, value))
        let k = max(0, min(bounds.width / 44, bounds.height / 24))
        var c = c
        if e.style.disabled { c.alpha *= 0.5 }
        let track = CGRect(x: bounds.midX - 22 * k, y: bounds.midY - 10 * k, width: 44 * k, height: 20 * k)
        c.fill(track, Radii(Double(track.height) / 2), palette.ink(e.style.offTint, "toggleOff").mixed(palette.ink(e.style.tint, "accent"), on))
        let knob = CGRect(x: track.minX + CGFloat(2 + 14 * value) * k, y: track.minY + 2 * k, width: 26 * k, height: 16 * k)
        c.shadow(knob, radius: Double(knob.height) / 2, dx: 0, dy: 0.5, blur: 1, Ink(0, 0, 0, 0.2))
        c.fill(knob, Radii(Double(knob.height) / 2), Ink(1, 1, 1))
    }

    private static func fraction(_ e: Element) -> CGFloat {
        let s = e.style
        if e.kind == .stepSlider { return s.stepCount > 1 ? CGFloat(s.value) / CGFloat(s.stepCount - 1) : 0 }
        let low = s.minValue, high = s.maxValue
        guard high > low else { return CGFloat(max(0, min(1, s.progress ?? s.value))) }
        return CGFloat(max(0, min(1, ((s.progress ?? s.value) - low) / (high - low))))
    }

    private func slider(_ e: Element, _ c: Canvas, _ rect: CGRect) {
        let f = Self.fraction(e)
        let tint = palette.ink(e.style.tint, "accent"), off = palette.ink(e.style.offTint, "track")
        if e.style.vertical {
            let x = rect.midX
            c.fill(CGRect(x: x - 2, y: rect.minY, width: 4, height: rect.height), Radii(2), off)
            c.fill(CGRect(x: x - 2, y: rect.maxY - rect.height * f, width: 4, height: rect.height * f), Radii(2), tint)
            c.fill(CGRect(x: x - 8, y: rect.maxY - 8 - (rect.height - 16) * f - 8, width: 16, height: 16), Radii(8), Ink(1, 1, 1))
            return
        }
        let y = rect.midY, knob = CGRect(x: rect.minX + (rect.width - 16) * f, y: y - 8, width: 16, height: 16)
        c.fill(CGRect(x: rect.minX, y: y - 2, width: rect.width, height: 4), Radii(2), off)
        c.fill(CGRect(x: rect.minX, y: y - 2, width: knob.midX - rect.minX, height: 4), Radii(2), tint)
        c.shadow(knob, radius: 8, dx: 0, dy: 1, blur: 2, Ink(0, 0, 0, 0.25))
        c.fill(knob, Radii(8), Ink(1, 1, 1))
    }

    private func progress(_ e: Element, _ c: Canvas, _ rect: CGRect) {
        let radii = Radii(Double(rect.height) / 2)
        c.fill(rect, radii, palette.ink(e.style.background, "track"))
        c.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width * Self.fraction(e), height: rect.height), radii, palette.ink(e.style.tint ?? e.style.foreground, "accent"))
    }

    private func spinner(_ e: Element, _ c: Canvas, _ rect: CGRect) {
        let side = min(rect.width, rect.height), width = Double(e.style.lineWidth ?? 2)
        let from = time.truncatingRemainder(dividingBy: 1) * 2 * .pi
        c.arc(CGPoint(x: rect.midX, y: rect.midY), Double(side) / 2 - width / 2, from, from + 1.6 * .pi, width: width, palette.ink(e.style.tint ?? e.effectiveForeground, "accent"))
        again(1.0 / 60)
    }

    private func ring(_ e: Element, _ c: Canvas, _ rect: CGRect) {
        let side = Double(min(rect.width, rect.height)), width = Double(e.style.lineWidth ?? 2)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let f = Double(Self.fraction(e))
        let ink = palette.ink(e.style.tint ?? e.effectiveForeground, "accent")
        c.arc(center, side / 2 - width / 2, 0, 2 * .pi, width: width, ink.faded(0.2))
        c.arc(center, side / 2 - width / 2, -.pi / 2, -.pi / 2 + 2 * .pi * max(0.02, f), width: width, ink)
    }

    private func waveform(_ e: Element, _ c: Canvas, _ rect: CGRect) {
        let peaks = (e.style.peaks.asList ?? []).map { max(0, min(1, $0.asDouble ?? 0)) }
        guard !peaks.isEmpty else { return }
        let count = max(1, min(peaks.count, Int(rect.width / 4)))
        let played = Double(Self.fraction(e)) * Double(count)
        let on = palette.ink(e.style.tint, "accent"), off = palette.ink(e.style.offTint, "track")
        for i in 0..<count {
            let height = max(2, CGFloat(peaks[i * peaks.count / count]) * rect.height)
            c.fill(CGRect(x: rect.minX + CGFloat(i) * 4, y: rect.maxY - height, width: 2, height: height), Radii(1), Double(i) < played ? on : off)
        }
    }

    private func stories(_ e: Element, _ c: Canvas, _ bounds: CGRect) {
        guard case let .record(r) = e.style.storyRing else { return }
        let count = min(64, r["count"]?.asInt ?? 0), unseen = r["unseen"]?.asInt ?? 0
        guard count > 0 else { return }
        let wide = r["lineWidth"]?.asDouble ?? 2, thin = r["seenWidth"]?.asDouble ?? 1
        let fresh = r["colors"]?.asList?.compactMap { palette.ink(ColorRef($0)) } ?? []
        let from = fresh.first ?? palette.ink(.token("storyUnreadStart"), "accent"), to = fresh.last ?? palette.ink(.token("storyUnreadEnd"), "accent")
        let seen = palette.ink(.token("storyRead"), "secondary")
        let radius = Double(min(bounds.width, bounds.height)) / 2 - wide / 2
        let gap = count > 1 ? min(0.2, .pi / Double(count) / 2) + wide / radius : 0
        for i in 0..<count {
            let isNew = i >= count - unseen
            let start = -.pi / 2 + Double(i) / Double(count) * 2 * .pi + gap / 2, end = -.pi / 2 + Double(i + 1) / Double(count) * 2 * .pi - gap / 2
            guard isNew else {
                c.arc(CGPoint(x: bounds.midX, y: bounds.midY), radius, start, end, width: thin, seen)
                continue
            }
            let parts = max(1, 16 / count)
            for k in 0..<parts {
                let a = start + (end - start) * Double(k) / Double(parts), b = start + (end - start) * Double(k + 1) / Double(parts)
                c.arc(CGPoint(x: bounds.midX, y: bounds.midY), radius, a, b, width: wide, from.mixed(to, (sin((a + b) / 2) + 1) / 2), round: true)
            }
        }
    }

    private func input(_ e: Element, _ c: Canvas, _ bounds: CGRect) {
        let active = field?.element === e ? field : nil
        restless = true
        if e.kind == .searchField {
            let ink = palette.ink(.token("secondary"), "secondary")
            c.arc(CGPoint(x: 15, y: bounds.midY - 1), 4.5, 0, 2 * .pi, width: 1.5, ink)
            loom_path_begin()
            c.move(18.3, Double(bounds.midY) + 2.3)
            c.line(21.3, Double(bounds.midY) + 5.3)
            loom_path_stroke(ink.faded(c.alpha).packed, Float(1.5 * c.t.magnitude), 1, 1)
        }
        let layout = FieldLayout(e, type, field: active, texts: texts)
        c.clipping(layout.area, Radii()) { inner in
            if let edit = active?.edit {
                for rect in layout.rects(edit.selection) { inner.fill(rect, palette.ink(.token("accent"), "accent").faded(0.3)) }
            }
            inner.text(layout.block, x: layout.left, y: layout.top, width: Double(layout.area.width), align: layout.align)
            guard let active else { return }
            let edit = active.edit, phase = max(0, time - active.since)
            for rect in layout.rects(edit.marked ?? 0..<0) {
                inner.fill(CGRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1), palette.ink(e.effectiveForeground, "text"))
            }
            guard edit.selection.isEmpty else { return }
            if phase.truncatingRemainder(dividingBy: 1) < 0.5 { inner.fill(layout.caret(edit.caret), palette.ink(e.style.caretColor, "accent")) }
            again(0.5 - phase.truncatingRemainder(dividingBy: 0.5) + 0.01)
        }
    }

    private func code(_ e: Element, _ c: Canvas) {
        let active = field?.element === e ? field : nil
        let digits = Array(active?.edit.text ?? texts.text(e))
        let face = Face(family: Palette.monospaced, size: 24, weight: Palette.weight("medium"))
        let ink = palette.ink(.token(e.style.disabled ? "secondary" : "text"), "text")
        for (index, cell) in FieldLayout(e, type, field: active, texts: texts).cells.enumerated() {
            let current = active != nil && !e.style.disabled && index == min(digits.count, max(1, e.style.columns) - 1)
            c.fill(cell, Radii(10), palette.ink(.token("surface"), "surface"), border: current ? 1 : 0, borderInk: palette.ink(.token("accent"), "accent"))
            guard digits.indices.contains(index) else { continue }
            let block = type.line(String(digits[index]), face, ink)
            c.text(block, x: Double(cell.minX), y: Double(cell.midY - block.size.height / 2), width: Double(cell.width), align: .center)
        }
    }

    private func scroller(_ e: Element, _ c: Canvas, _ bounds: CGRect) {
        guard e.kind == .scroll, let scrolled, scrolled.element === e, e.maxScrollOffset > 0 else { return }
        let age = time - scrolled.at
        guard age < 1.2 else { return }
        let size = max(24, bounds.height * bounds.height / max(1, e.contentSize.height))
        let y = (bounds.height - size - 4) * e.scrollOffset.y / e.maxScrollOffset + 2
        c.fill(CGRect(x: bounds.width - 8, y: y, width: 6, height: size), Radii(3), palette.ink(.token("text"), "text").faded(0.35 * min(1, (1.2 - age) / 0.3)))
        again(age < 0.9 ? 0.9 - age : 1.0 / 60)
    }
}
