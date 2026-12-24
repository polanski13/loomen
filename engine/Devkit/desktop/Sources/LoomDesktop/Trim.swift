import Foundation
import LoomCore

struct Trim: Equatable {
    typealias Point = (x: Double, y: Double)

    static let whole = Lanes(0, 1, 0, 0)

    let start: Double
    let end: Double

    init?(_ lanes: Lanes) {
        guard lanes != Self.whole else { return nil }
        (start, end) = (min(1, max(0, lanes.x)), min(1, max(0, lanes.y)))
    }

    static func lanes(_ stroke: Value) -> Lanes {
        guard stroke != .null else { return whole }
        let fields = stroke.fields
        return Lanes(fields?["start"]?.asDouble ?? 0, fields?["end"]?.asDouble ?? fields?["value"]?.asDouble ?? stroke.asDouble ?? 1, 0, 0)
    }

    struct Curve {
        static let steps = 32

        let points: [Point]
        let marks: [Double]

        var length: Double { marks[Self.steps] }

        init(_ a: Point, _ b: Point, _ c: Point, _ d: Point) {
            points = [a, b, c, d]
            var last = a, total = 0.0, marks = [0.0]
            for step in 1...Self.steps {
                let next = Self.at(points, Double(step) / Double(Self.steps))
                total += hypot(next.x - last.x, next.y - last.y)
                marks.append(total)
                last = next
            }
            self.marks = marks
        }

        init(from a: Point, to b: Point) {
            self.init(a, (a.x + (b.x - a.x) / 3, a.y + (b.y - a.y) / 3), (a.x + (b.x - a.x) * 2 / 3, a.y + (b.y - a.y) * 2 / 3), b)
        }

        static func mix(_ a: Point, _ b: Point, _ t: Double) -> Point { (a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t) }

        static func split(_ p: [Point], _ t: Double) -> (left: [Point], right: [Point]) {
            let ab = mix(p[0], p[1], t), bc = mix(p[1], p[2], t), cd = mix(p[2], p[3], t)
            let abc = mix(ab, bc, t), bcd = mix(bc, cd, t), middle = mix(abc, bcd, t)
            return ([p[0], ab, abc, middle], [middle, bcd, cd, p[3]])
        }

        static func at(_ p: [Point], _ t: Double) -> Point { split(p, t).left[3] }

        private func place(_ distance: Double) -> Double {
            guard distance > 0 else { return 0 }
            guard distance < length else { return 1 }
            let step = max(1, marks.firstIndex { $0 >= distance } ?? Self.steps), span = marks[step] - marks[step - 1]
            return (Double(step - 1) + (span > 0 ? (distance - marks[step - 1]) / span : 0)) / Double(Self.steps)
        }

        func cut(_ from: Double, _ to: Double) -> [Point] {
            let low = place(from), high = place(to)
            let left = high < 1 ? Self.split(points, high).left : points
            return low > 0 ? Self.split(left, high > 0 ? low / high : 0).right : left
        }
    }

    static func curves(_ c: VectorContent, _ n: VectorNode) -> [Curve] {
        var made: [Curve] = [], first: Point = (0, 0), last: Point = (0, 0)
        c.steps(n) { verb, p in
            switch verb {
            case .move: first = p[0]
            case .line: made.append(Curve(from: last, to: p[0]))
            case .quad: made.append(Curve(last, Curve.mix(last, p[0], 2.0 / 3), Curve.mix(p[1], p[0], 2.0 / 3), p[1]))
            case .cubic: made.append(Curve(last, p[0], p[1], p[2]))
            case .close: if last != first { made.append(Curve(from: last, to: first)) }
            }
            last = verb == .close ? first : p.last ?? last
        }
        return made
    }

    func pieces(_ curves: [Curve]) -> [[Point]] {
        let total = curves.reduce(0) { $0 + $1.length }, from = start * total, to = end * total
        var made: [[Point]] = [], at = 0.0
        for curve in curves {
            let low = max(from, at) - at, high = min(to, at + curve.length) - at
            if high > low { made.append(curve.cut(low, high)) }
            at += curve.length
        }
        return made
    }
}

extension Canvas {
    func outline(_ c: VectorContent, _ n: VectorNode) {
        guard let trim else { return trace(c, n) }
        var last: Trim.Point?
        for piece in trim.pieces(Trim.curves(c, n)) {
            if last.map({ $0 != piece[0] }) ?? true { move(piece[0].x, piece[0].y) }
            cubic(piece[1].x, piece[1].y, piece[2].x, piece[2].y, piece[3].x, piece[3].y)
            last = piece[3]
        }
    }
}
