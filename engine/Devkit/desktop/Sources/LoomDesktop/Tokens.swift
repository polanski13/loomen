import CLoomHost
import Foundation
import LoomCore

struct Tokens {
    struct Chip {
        let id: Int
        let title: TextBlock
        let frame: CGRect
        var cross: CGRect { CGRect(x: frame.maxX - Tokens.trail - Tokens.mark, y: frame.minY + ((Tokens.height - Tokens.mark) / 2).rounded(), width: Tokens.mark, height: Tokens.mark) }
    }

    static let height: CGFloat = 22, chrome: CGFloat = 34, lead: CGFloat = 9, trail: CGFloat = 8, mark: CGFloat = 13, gap = CGSize(width: 5, height: 4), tallest: CGFloat = 108
    private static let least: CGFloat = 80, lowest: CGFloat = 30

    let chips: [Chip]
    let entry: CGRect
    let height: CGFloat

    static func place(_ widths: [CGFloat], within width: CGFloat) -> (origins: [CGPoint], end: CGPoint, height: CGFloat) {
        var point = CGPoint(x: gap.width, y: gap.height), origins: [CGPoint] = []
        for (index, taken) in widths.enumerated() {
            origins.append(point)
            point.x += taken + gap.width
            let next = widths.indices.contains(index + 1) ? widths[index + 1] : min(least, width / 3)
            if width - (point.x + next + gap.width) < gap.width { point = CGPoint(x: gap.width, y: point.y + Self.height + gap.height) }
        }
        return (origins, point, max(point.y + Self.height + gap.height, lowest))
    }

    init(_ e: Element, _ type: Typesetter, width: CGFloat) {
        let face = type.palette.face(e.effectiveFont), ink = type.palette.ink(.token("accentText"), "accentText"), room = Double(max(1, width - 10 - Self.chrome))
        let list: [Value] = e.style.steps.asList ?? []
        let named = list.enumerated().map { index, item -> (Int, TextBlock) in
            let title = item.fields?["title"]?.text ?? item.fields?["name"]?.text ?? item.text
            return (item.fields?["id"]?.asInt ?? index, type.block(Typesetter.Key(spans: [Span(text: title, face: face, ink: ink)], width: room, limit: 1, truncation: 0)))
        }
        let placed = Self.place(named.map { $0.1.size.width + Self.chrome }, within: width), over = max(0, placed.height - Self.tallest)
        chips = zip(named, placed.origins).map { item, origin in
            Chip(id: item.0, title: item.1, frame: CGRect(x: origin.x, y: origin.y - over, width: item.1.size.width + Self.chrome, height: Self.height))
        }
        let left = placed.end.x + (chips.isEmpty ? 3 : 5)
        entry = CGRect(x: left, y: placed.end.y - over, width: max(0, width - left - Self.gap.width), height: Self.height)
        height = min(placed.height, Self.tallest)
    }

    func chip(at p: CGPoint) -> Chip? { chips.first { $0.frame.contains(p) } }
}

struct Pops {
    static let small = 0.6
    private static let settled = LoomCurve.settling(mass: 1, stiffness: 420, damping: 30), spring = LoomCurve(kind: .spring(mass: 1, stiffness: 420, damping: 30, springDuration: settled), duration: settled, delay: 0), fading = Motions.timing("easeOut", 0.2)
    private var known: [Int: CGPoint] = [:]
    private var moves: [Int: Track] = [:]
    private var births: [Int: Double] = [:]
    private var begun = false

    mutating func show(_ chips: [Tokens.Chip], at time: Double, animated: Bool) {
        var next: [Int: CGPoint] = [:]
        for chip in chips {
            next[chip.id] = chip.frame.origin
            guard begun, animated else { continue }
            guard let old = known[chip.id] else { births[chip.id] = time; continue }
            guard old != chip.frame.origin else { continue }
            let from = origin(chip, at: time, resting: old)
            moves[chip.id] = Track(target: .drift, from: Lanes(Double(from.x), Double(from.y), 0, 0), to: Lanes(Double(chip.frame.minX), Double(chip.frame.minY), 0, 0), start: time, curve: Self.spring)
        }
        moves = moves.filter { next[$0.key] != nil && $0.value.end > time }
        births = births.filter { next[$0.key] != nil && $0.value + Self.spring.duration > time }
        (known, begun) = (next, true)
    }

    private func origin(_ chip: Tokens.Chip, at time: Double, resting: CGPoint) -> CGPoint { moves[chip.id].map { let at = $0.value(at: time); return CGPoint(x: at.x, y: at.y) } ?? resting }

    func look(_ chip: Tokens.Chip, at time: Double) -> (origin: CGPoint, scale: Double, opacity: Double) {
        let at = origin(chip, at: time, resting: chip.frame.origin)
        guard let birth = births[chip.id] else { return (at, 1, 1) }
        let grow = Track(target: .grow, from: Lanes(repeating: Self.small), to: Lanes(repeating: 1), start: birth, curve: Self.spring), fade = Track(target: .fade, from: Lanes(), to: Lanes(repeating: 1), start: birth, curve: Self.fading)
        return (at, grow.value(at: time).x, min(1, max(0, fade.value(at: time).x)))
    }

    var live: Bool { !moves.isEmpty || !births.isEmpty }
}

extension Painter {
    func tokens(_ e: Element, _ shown: Shown, _ c: Canvas, _ bounds: CGRect) {
        let row = Tokens(e, type, width: bounds.width), failed = Set((e.style.markers.asList ?? []).compactMap(\.asInt)), chosen = field?.element === e ? field?.chip : nil
        var pops = shown.pops ?? Pops()
        pops.show(row.chips, at: time, animated: !motions.landing)
        shown.pops = pops
        if pops.live { motions.keep() }
        guard !row.chips.isEmpty else { return }
        c.clipping(bounds, Radii(10)) { inner in
            for chip in row.chips {
                let look = pops.look(chip, at: time), size = chip.frame.size, cross = chip.cross
                var c = inner
                c.alpha *= look.opacity
                c.t = Affine.scale(look.scale, look.scale).then(.translation(Double(look.origin.x + size.width / 2), Double(look.origin.y + size.height / 2))).then(c.t)
                let plate = palette.ink(.token(failed.contains(chip.id) ? "red" : chip.id == chosen ? "accentSelect" : "accent"), "accent"), x = -Double(size.width / 2), y = -Double(size.height / 2)
                c.fill(CGRect(x: x, y: y, width: Double(size.width), height: Double(size.height)), Radii(Double(Tokens.height / 2)), plate)
                c.text(chip.title, x: x + Double(Tokens.lead), y: ((Double(size.height) - Double(chip.title.size.height)) / 2).rounded() - 1 + y, width: Double(chip.title.size.width), align: .start)
                guard case let .vector(mark, _)? = images.art("icon.searchClear") else { continue }
                let ink = palette.ink(.token("accentText"), "accentText").faded(0.7)
                c.vector(mark, cross.offsetBy(dx: -chip.frame.midX, dy: -chip.frame.midY), current: ink, tint: ink)
            }
        }
    }
}
