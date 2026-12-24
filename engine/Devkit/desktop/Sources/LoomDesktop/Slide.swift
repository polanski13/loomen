import CLoomHost
import Foundation
import LoomCore

struct Slide {
    enum Target { case first(Double?), anchor(String, Double), reveal(Double), offset(Double), by(Double) }

    fileprivate struct Request {
        let id: String
        let target: Target
        let seconds: Double
    }

    fileprivate struct Flight {
        weak var element: Element?
        let from: Double
        let to: Double?
        let start: Double
        let curve: LoomCurve
    }

    static let seconds = 0.35
    fileprivate var requests: [Request] = []
    fileprivate var flights: [Flight] = []

    var active: Bool { !requests.isEmpty || !flights.isEmpty }

    mutating func ask(_ id: String, _ target: Target, over seconds: Double) { requests.append(Request(id: id, target: target, seconds: max(0, seconds))) }

    mutating func stop() { (requests, flights) = ([], []) }

    static let library: Void = {
        func install(_ name: String, _ target: @escaping ([Value]) -> Target?, animated: Int) {
            LoomStandardLibrary.pluginActions["scroll.\(name)"] = { arguments, call in
                guard let screen = call.origin as? Screen, let id = arguments.first?.asString, let target = target(arguments) else { return }
                screen.slide.ask(id, target, over: arguments.count <= animated || arguments[animated].isTruthy ? seconds : 0)
                loom_host_redraw()
            }
        }
        func number(_ arguments: [Value], _ index: Int) -> Double? { arguments.count > index ? arguments[index].asDouble.flatMap { $0.isFinite ? $0 : nil } : nil }
        install("to", { .anchor($0.count > 1 ? $0[1].asString ?? "" : "", number($0, 3) ?? 0) }, animated: 2)
        install("by", { number($0, 1).map(Target.by) }, animated: 2)
        install("toOffset", { number($0, 1).map(Target.offset) }, animated: 2)
        install("reveal", { .reveal(number($0, 1) ?? 0) }, animated: 2)
    }()
}

extension Element {
    fileprivate var across: Bool { kind == .hscroll }
    fileprivate var limit: Double { across ? max(0, Double(contentSize.width - frame.width)) : Double(maxScrollOffset) }
    fileprivate var span: Double { Double(across ? frame.width : frame.height) }

    fileprivate var place: Double {
        get { Double(across ? scrollOffset.x : scrollOffset.y) }
        set { if across { scrollOffset.x = CGFloat(newValue) } else { scrollOffset.y = CGFloat(newValue) } }
    }

    func first(_ found: (Element) -> Bool) -> Element? {
        if found(self) { return self }
        for child in children { if let match = child.first(found) { return match } }
        return nil
    }

    fileprivate func holder(_ fits: (Element) -> Bool) -> Element? {
        var parent = layoutParent
        while let e = parent, !fits(e) { parent = e.layoutParent }
        return parent
    }
}

extension Screen {
    func offset(of id: String) -> Double? { runtime.root.first { $0.kind.isScroll && (id.isEmpty || $0.style.id == id) }?.place }

    func glide(at time: Double) -> Bool {
        let requests = slide.requests
        slide.requests = []
        var moved = false
        for request in requests { if perform(request, at: time) { moved = true } }
        slide.flights.removeAll { flight in
            guard let e = flight.element else { return true }
            let part = flight.curve.progress(at: time - flight.start), to = min(flight.to ?? e.limit, e.limit)
            let next = part == 1 ? to : max(0, min(e.limit, flight.from + (to - flight.from) * part))
            if e.place != next { (e.place, moved) = (next, true) }
            if !e.across { e.sticksToBottom = part == 1 && next >= e.limit - 0.5 }
            return part == 1
        }
        return moved
    }

    private func perform(_ request: Slide.Request, at time: Double) -> Bool {
        if case let .first(place) = request.target {
            guard let scroll = runtime.root.first({ $0.kind.isScroll && !$0.across }) else { return false }
            return start(scroll, to: place, over: request.seconds, at: time)
        }
        func find() -> Element? { runtime.root.first { $0.style.id == request.id } }
        var found = find()
        if found == nil, runtime.realizeRow(withId: request.id) != nil {
            relayout()
            found = find()
        }
        guard let e = found, !e.style.hidden else { return false }
        switch request.target {
        case .first: return false
        case let .offset(offset): return e.kind.isScroll && start(e, to: offset, over: request.seconds, at: time)
        case let .by(delta): return e.kind.isScroll && start(e, to: e.place + delta, over: request.seconds, at: time)
        case let .anchor(anchor, _) where e.kind.isScroll: return start(e, to: ["bottom", "trailing", "end"].contains(anchor) ? nil : 0, over: request.seconds, at: time)
        case let .anchor(anchor, offset):
            guard let scroll = e.holder({ $0.kind.isScroll }), let target = Self.target(anchor, shown(e, in: scroll), scroll) else { return false }
            return start(scroll, to: target + offset, over: request.seconds, at: time)
        case let .reveal(gap):
            guard let scroll = e.holder({ $0.kind == .scroll }) else { return false }
            let row = shown(e, in: scroll), top = Double(scroll.contentInsetTop), low = scroll.place + top, high = scroll.place + scroll.span - Double(scroll.contentInsetBottom)
            return !(row.lowerBound >= low && row.upperBound <= high) && start(scroll, to: row.lowerBound - top - gap, over: request.seconds, at: time)
        }
    }

    private func shown(_ e: Element, in scroll: Element) -> ClosedRange<Double> {
        let row = area(e), port = area(scroll), low = Double(scroll.across ? row.minX - port.minX : row.minY - port.minY) + scroll.place
        return low...low + Double(scroll.across ? row.width : row.height)
    }

    private static func target(_ anchor: String, _ row: ClosedRange<Double>, _ scroll: Element) -> Double? {
        let last = row.upperBound - scroll.span
        switch anchor {
        case "top", "leading", "start": return row.lowerBound
        case "center": return (row.lowerBound + last) / 2
        case "bottom", "trailing", "end": return last
        default: return row.lowerBound < scroll.place ? row.lowerBound : last > scroll.place ? min(row.lowerBound, last) : nil
        }
    }

    private func start(_ scroll: Element, to target: Double?, over seconds: Double, at time: Double) -> Bool {
        let to = max(0, min(scroll.limit, target ?? scroll.limit)), from = scroll.place, far = abs(from - to) > scroll.span
        slide.flights.removeAll { $0.element === scroll }
        guard seconds > 0, from != to else {
            scroll.place = to
            if !scroll.across { scroll.sticksToBottom = to >= scroll.limit - 0.5 }
            return from != to
        }
        let near = far ? max(0, min(scroll.limit, from < to ? to - scroll.span : to + scroll.span)) : from
        slide.flights.append(Slide.Flight(element: scroll, from: near, to: target.map { _ in to }, start: time, curve: LoomCurve(kind: .bezier(0.5, 1 + 0.4 / 3, 1, 1), duration: seconds, delay: 0)))
        scroll.place = near
        return far
    }
}
