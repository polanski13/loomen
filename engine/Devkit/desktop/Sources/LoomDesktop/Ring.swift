import Foundation
import LoomCore

extension Screen {
    func skipsTab(_ e: Element) -> Bool {
        runtime.hasTabOptOuts && sequence(first: e, next: { $0.parent }).contains { $0.style.skipsTab }
    }

    func ring(_ id: UInt64, part: UInt32) {
        unring()
        guard let node = described[Described(id: id, part: part)], let owner = node.screen else { return }
        owner.ringed = node.element
    }

    func ringFrame(in size: CGSize) -> (ring: CGRect, radius: Double, port: CGRect)? {
        guard let e = ringed, e.parent != nil, !e.style.hidden else { return nil }
        func place(_ x: Element) -> CGRect { window(x).bounds(CGRect(origin: .zero, size: x.frame.size)) }
        let frame = place(e), ring = frame.insetBy(dx: -3, dy: -3)
        var port = CGRect(origin: .zero, size: size), parent = e.parent
        while let x = parent {
            if x.style.hidden { return nil }
            if x.kind.isScroll {
                let view = place(x)
                guard view.intersects(frame) else { return nil }
                port = port.intersection(view.insetBy(dx: -3, dy: -3))
            }
            parent = x.parent
        }
        return port.intersects(ring) ? (ring, max(4, min(Double(e.style.cornerRadius) + 3, Double(ring.height) / 2)), port) : nil
    }

    func drawRing(on canvas: Canvas, in size: CGSize, _ ink: Ink) {
        guard let (ring, radius, port) = ringFrame(in: size) else { return }
        canvas.clipping(port, Radii()) { $0.fill(ring, Radii(radius), nil, border: 2, borderInk: ink.faded(0.6)) }
    }
}
