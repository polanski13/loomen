import Foundation
import LoomCore

enum Crop: Equatable {
    case none, straight, round

    init(_ ink: CGRect, _ bounds: CGRect, _ inner: CGRect, _ radii: Radii) {
        let corner = max(radii.tl, radii.tr, radii.br, radii.bl) * 0.3
        if corner > 0, !bounds.insetBy(dx: corner, dy: corner).contains(ink) {
            self = .round
        } else {
            self = inner.insetBy(dx: -0.01, dy: -0.01).contains(ink) ? .none : .straight
        }
    }
}

extension Painter {
    func cropped(_ vector: LoomVector, _ c: Canvas, _ bounds: CGRect, _ inner: CGRect, _ radii: Radii, _ draw: (Canvas) -> Void) {
        let ink = inks[vector.digest] ?? vector.content.ink
        if inks.count >= 512 { inks = [:] }
        inks[vector.digest] = ink
        guard !ink.isNull else { return }
        let placed = vector.content.fit(inner.size).then(.translation(Double(inner.minX), Double(inner.minY))).bounds(ink)
        switch Crop(placed, bounds, inner, radii) {
        case .none: draw(c)
        case .straight: c.clipping(inner, Radii(), draw)
        case .round: c.masked(c.t.bounds(bounds), draw) { $0.fill(bounds, radii, Ink(0, 0, 0, 1)) }
        }
    }
}
