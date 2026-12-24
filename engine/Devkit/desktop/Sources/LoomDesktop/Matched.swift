import Foundation
import LoomCore

extension Shown {
    var place: Affine { now.transform(extra).then(host?.content ?? Affine()) }
    var content: Affine { Affine.translation(-roll.x, -roll.y).then(place) }
    var spot: CGRect { place.bounds(CGRect(origin: .zero, size: now.size)) }
}

struct Matched {
    private var left: [String: (spot: CGRect, shown: Shown)] = [:]

    var isEmpty: Bool { left.isEmpty }

    mutating func clear() { if !left.isEmpty { left = [:] } }

    mutating func collect(_ roots: [Element], drawn: (Shown) -> Bool) {
        var waiting = roots
        while let e = waiting.popLast() {
            let id = e.style.matchedGeometry
            if !id.isEmpty, let shown = e.renderObject as? Shown, drawn(shown) { left[id] = (shown.spot, shown) }
            waiting += e.children
        }
    }

    mutating func take(_ id: String, in host: Shown?) -> Lanes? {
        guard !id.isEmpty, let old = left.removeValue(forKey: id), let back = (host?.content ?? Affine()).inverse else { return nil }
        old.shown.replaced = true
        let start = back.bounds(old.spot)
        return Lanes(Double(start.minX), Double(start.minY), Double(start.width), Double(start.height))
    }
}
