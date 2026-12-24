import Foundation

enum Carve {
    case box(CGRect, Radii), path([CGPoint])

    private static let slack = 0.01, near = 0.5
    private static let sides: [(x: Double, y: Double)] = [(1, 1), (-1, 1), (-1, -1), (1, -1)]

    static func shape(_ area: CGRect, _ radii: Radii, in clip: CGRect, _ rounds: Radii) -> Carve {
        let shared = area.intersection(clip)
        guard !shared.isNull, shared.width > 0, shared.height > 0 else { return .box(.zero, radii) }
        let own = radii.clamped(area.size).corners, outer = rounds.clamped(clip.size).corners
        var sharp = own, corners = own, touched: [Int] = [], cropped = false, exact = true
        for (i, side) in sides.enumerated() {
            let (a, c, s) = (point(area, side), point(clip, side), point(shared, side))
            let cut = max((c.x - a.x) * side.x, (c.y - a.y) * side.y), u = (s.x - c.x) * side.x, v = (s.y - c.y) * side.y
            let (r, round) = (own[i], outer[i])
            if cut > slack { sharp[i] = 0 }
            guard u < round, v < round, !holds(round - u - r, round - v - r, r, round, cut) else { continue }
            touched.append(i)
            corners[i] = round
            sharp[i] = round
            cropped = cropped || cut > slack
            if u > near || v > near || cut > slack && r > cut { exact = false }
        }
        if touched.isEmpty { return .box(area, radii) }
        func fits(_ all: [Double], _ rect: CGRect) -> Bool { all.allSatisfy { $0 <= Double(min(rect.width, rect.height)) / 2 } }
        if exact, !cropped, fits(corners, shared) { return .box(area, Radii(corners)) }
        if exact, fits(sharp, shared), !zip(sides, own).enumerated().contains(where: { i, pair in !touched.contains(i) && torn(area, clip, pair.0, pair.1) }) { return .box(shared, Radii(sharp)) }
        return .path(touched.reduce(outline(area, own)) { points, i in trimmed(points, corner: point(clip, sides[i]), side: sides[i], round: outer[i]) })
    }

    static func close(_ area: CGRect, _ radii: Radii, in clip: CGRect, _ rounds: Radii) -> (CGRect, Radii) {
        let shared = area.intersection(clip), outer = rounds.corners
        return (shared, Radii(zip(sides, radii.corners).enumerated().map { i, pair in
            let (s, c) = (point(shared, pair.0), point(clip, pair.0))
            return abs(s.x - c.x) < near && abs(s.y - c.y) < near ? max(pair.1, outer[i]) : pair.1
        }))
    }

    static func ring(_ area: CGRect, _ radii: Radii, _ border: Double) -> (CGRect, Radii) {
        (area.insetBy(dx: CGFloat(border), dy: CGFloat(border)), radii.clamped(area.size).map { max(0, $0 - border) })
    }

    private static func holds(_ a: Double, _ b: Double, _ r: Double, _ round: Double, _ cut: Double) -> Bool {
        guard cut <= slack else { return false }
        return r >= round || a < 0 || b < 0 || (a * a + b * b).squareRoot() + r <= round + slack
    }

    private static func torn(_ area: CGRect, _ clip: CGRect, _ side: (x: Double, y: Double), _ r: Double) -> Bool {
        let (a, c) = (point(area, side), point(clip, side)), cut = max((c.x - a.x) * side.x, (c.y - a.y) * side.y)
        return cut > slack && r > cut
    }

    private static func point(_ rect: CGRect, _ side: (x: Double, y: Double)) -> (x: Double, y: Double) {
        (Double(side.x > 0 ? rect.minX : rect.maxX), Double(side.y > 0 ? rect.minY : rect.maxY))
    }

    private static func pieces(_ r: Double) -> Int { max(4, Int((r.squareRoot() * 3.5).rounded(.up))) }

    static func outline(_ rect: CGRect, _ own: [Double]) -> [CGPoint] {
        var points: [CGPoint] = []
        for (i, side) in sides.enumerated() {
            let corner = point(rect, side), r = own[i], x = corner.x + side.x * r, y = corner.y + side.y * r
            guard r > 0 else { points.append(CGPoint(x: corner.x, y: corner.y)); continue }
            let count = pieces(r), start = Double(i + 2) * .pi / 2
            for k in 0...count {
                let turn = start + Double(k) / Double(count) * .pi / 2
                points.append(CGPoint(x: x + cos(turn) * r, y: y + sin(turn) * r))
            }
        }
        return points
    }

    private static func trimmed(_ points: [CGPoint], corner: (x: Double, y: Double), side: (x: Double, y: Double), round: Double) -> [CGPoint] {
        let x = corner.x + side.x * round, y = corner.y + side.y * round, count = pieces(round)
        return (0..<count).reduce(points) { points, k in
            let turn = (Double(k) + 0.5) / Double(count) * .pi / 2, dx = -side.x * cos(turn), dy = -side.y * sin(turn)
            func over(_ p: CGPoint) -> Double { (Double(p.x) - x) * dx + (Double(p.y) - y) * dy - round }
            var kept: [CGPoint] = []
            for (i, p) in points.enumerated() {
                let last = points[(i + points.count - 1) % points.count], (a, b) = (over(last), over(p))
                if (a > 0) != (b > 0) {
                    let part = CGFloat(a / (a - b))
                    kept.append(CGPoint(x: last.x + (p.x - last.x) * part, y: last.y + (p.y - last.y) * part))
                }
                if b <= 0 { kept.append(p) }
            }
            return kept
        }
    }
}

extension Radii {
    init(_ corners: [Double]) { (tl, tr, br, bl) = (corners[0], corners[1], corners[2], corners[3]) }

    var corners: [Double] { [tl, tr, br, bl] }
}
