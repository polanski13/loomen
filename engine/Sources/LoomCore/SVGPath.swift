import Foundation

public struct NumberScanner {
    public let b: [UInt8]
    public var i = 0

    public init(_ s: String) { b = Array(s.utf8) }

    public var atEnd: Bool { i >= b.count }

    public static func isSpace(_ b: UInt8) -> Bool { b == 0x20 || b == 0x09 || b == 0x0a || b == 0x0d }

    public mutating func skipSeparators() {
        while i < b.count, Self.isSpace(b[i]) || b[i] == UInt8(ascii: ",") { i += 1 }
    }

    public mutating func skipSpace() {
        while i < b.count, Self.isSpace(b[i]) { i += 1 }
    }

    public func isDigit(_ k: Int) -> Bool { k < b.count && b[k] >= 0x30 && b[k] <= 0x39 }

    public mutating func number() -> Double? {
        skipSeparators()
        let start = i
        var k = i
        if k < b.count, b[k] == UInt8(ascii: "+") || b[k] == UInt8(ascii: "-") { k += 1 }
        let integerStart = k
        var digits = false
        while isDigit(k) { k += 1; digits = true }
        let integerEnd = k
        if k < b.count, b[k] == UInt8(ascii: ".") {
            k += 1
            while isDigit(k) { k += 1; digits = true }
        }
        guard digits else { return nil }
        let significandEnd = k
        if k < b.count, b[k] == UInt8(ascii: "e") || b[k] == UInt8(ascii: "E") {
            var e = k + 1
            if e < b.count, b[e] == UInt8(ascii: "+") || b[e] == UInt8(ascii: "-") { e += 1 }
            if isDigit(e) {
                while isDigit(e) { e += 1 }
                k = e
            }
        }
        i = k
        if k == significandEnd, k - integerStart <= 15 {
            var significand: UInt64 = 0
            var scale: UInt64 = 1
            for index in integerStart..<k where index != integerEnd {
                significand = significand * 10 + UInt64(b[index] - 0x30)
                if index > integerEnd { scale *= 10 }
            }
            let magnitude = Double(significand) / Double(scale)
            return b[start] == UInt8(ascii: "-") ? -magnitude : magnitude
        }
        guard let v = Double(String(decoding: b[start..<k], as: UTF8.self)), v.isFinite else { return nil }
        return v
    }

    public mutating func flag() -> Bool? {
        skipSeparators()
        guard i < b.count, b[i] == UInt8(ascii: "0") || b[i] == UInt8(ascii: "1") else { return nil }
        defer { i += 1 }
        return b[i] == UInt8(ascii: "1")
    }

    public mutating func letter() -> UInt8? {
        skipSeparators()
        guard i < b.count else { return nil }
        let c = b[i] | 0x20
        guard c >= UInt8(ascii: "a"), c <= UInt8(ascii: "z"), c != UInt8(ascii: "e") else { return nil }
        i += 1
        return b[i - 1]
    }

    public mutating func rest() -> String {
        skipSpace()
        let s = String(decoding: b[i...], as: UTF8.self)
        i = b.count
        return s
    }
}

public struct PathSink {
    public var points: [Float]
    public var verbs: [UInt8]
    public var x: Double = 0, y: Double = 0
    public var sx: Double = 0, sy: Double = 0

    public init(points: [Float] = [], verbs: [UInt8] = []) { (self.points, self.verbs) = (points, verbs) }

    public mutating func move(_ px: Double, _ py: Double) {
        verbs.append(VectorVerb.move.rawValue)
        points.append(Float(px))
        points.append(Float(py))
        x = px; y = py; sx = px; sy = py
    }

    public mutating func line(_ px: Double, _ py: Double) {
        verbs.append(VectorVerb.line.rawValue)
        points.append(Float(px))
        points.append(Float(py))
        x = px; y = py
    }

    public mutating func cubic(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ px: Double, _ py: Double) {
        verbs.append(VectorVerb.cubic.rawValue)
        points.append(Float(a))
        points.append(Float(b))
        points.append(Float(c))
        points.append(Float(d))
        points.append(Float(px))
        points.append(Float(py))
        x = px; y = py
    }

    public mutating func quad(_ a: Double, _ b: Double, _ px: Double, _ py: Double) {
        verbs.append(VectorVerb.quad.rawValue)
        points.append(Float(a))
        points.append(Float(b))
        points.append(Float(px))
        points.append(Float(py))
        x = px; y = py
    }

    public mutating func close() {
        verbs.append(VectorVerb.close.rawValue)
        x = sx; y = sy
    }

    public static let kappa = 0.5522847498307936

    public mutating func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) {
        let kx = rx * PathSink.kappa, ky = ry * PathSink.kappa
        move(cx + rx, cy)
        cubic(cx + rx, cy + ky, cx + kx, cy + ry, cx, cy + ry)
        cubic(cx - kx, cy + ry, cx - rx, cy + ky, cx - rx, cy)
        cubic(cx - rx, cy - ky, cx - kx, cy - ry, cx, cy - ry)
        cubic(cx + kx, cy - ry, cx + rx, cy - ky, cx + rx, cy)
        close()
    }

    public mutating func rect(_ x0: Double, _ y0: Double, _ w: Double, _ h: Double, _ rx: Double, _ ry: Double) {
        guard rx > 0, ry > 0 else {
            move(x0, y0); line(x0 + w, y0); line(x0 + w, y0 + h); line(x0, y0 + h); close()
            return
        }
        let kx = rx * (1 - PathSink.kappa), ky = ry * (1 - PathSink.kappa)
        move(x0 + rx, y0)
        line(x0 + w - rx, y0)
        cubic(x0 + w - kx, y0, x0 + w, y0 + ky, x0 + w, y0 + ry)
        line(x0 + w, y0 + h - ry)
        cubic(x0 + w, y0 + h - ky, x0 + w - kx, y0 + h, x0 + w - rx, y0 + h)
        line(x0 + rx, y0 + h)
        cubic(x0 + kx, y0 + h, x0, y0 + h - ky, x0, y0 + h - ry)
        line(x0, y0 + ry)
        cubic(x0, y0 + ky, x0 + kx, y0, x0 + rx, y0)
        close()
    }

    public mutating func parse(_ d: String, maxPoints: Int) -> Bool {
        var s = NumberScanner(d)
        var command: UInt8 = 0
        var lastCubic: (Double, Double)?
        var lastQuad: (Double, Double)?
        let start = points.count
        var opened = false
        while true {
            s.skipSeparators()
            if s.atEnd { return true }
            guard points.count - start < maxPoints else { return false }
            let save = s.i
            if let l = s.letter() {
                command = l
            } else {
                s.i = save
                guard command != 0, command | 0x20 != UInt8(ascii: "z") else { return false }
            }
            let rel = command >= UInt8(ascii: "a")
            let ox = rel ? x : 0, oy = rel ? y : 0
            let upper = command & ~0x20
            if upper != UInt8(ascii: "M"), !opened {
                if upper == UInt8(ascii: "Z") { continue }
                return false
            }
            var nextCubic: (Double, Double)?
            var nextQuad: (Double, Double)?
            switch upper {
            case UInt8(ascii: "M"):
                guard let a = s.number(), let b = s.number() else { return false }
                move(ox + a, oy + b)
                opened = true
                command = rel ? UInt8(ascii: "l") : UInt8(ascii: "L")
            case UInt8(ascii: "L"):
                guard let a = s.number(), let b = s.number() else { return false }
                line(ox + a, oy + b)
            case UInt8(ascii: "H"):
                guard let a = s.number() else { return false }
                line(ox + a, y)
            case UInt8(ascii: "V"):
                guard let b = s.number() else { return false }
                line(x, oy + b)
            case UInt8(ascii: "C"):
                guard let a = s.number(), let b = s.number(), let c1 = s.number(), let d1 = s.number(), let e = s.number(), let f = s.number() else { return false }
                cubic(ox + a, oy + b, ox + c1, oy + d1, ox + e, oy + f)
                nextCubic = (ox + c1, oy + d1)
            case UInt8(ascii: "S"):
                guard let c1 = s.number(), let d1 = s.number(), let e = s.number(), let f = s.number() else { return false }
                let r = lastCubic.map { (2 * x - $0.0, 2 * y - $0.1) } ?? (x, y)
                cubic(r.0, r.1, ox + c1, oy + d1, ox + e, oy + f)
                nextCubic = (ox + c1, oy + d1)
            case UInt8(ascii: "Q"):
                guard let a = s.number(), let b = s.number(), let e = s.number(), let f = s.number() else { return false }
                quad(ox + a, oy + b, ox + e, oy + f)
                nextQuad = (ox + a, oy + b)
            case UInt8(ascii: "T"):
                guard let e = s.number(), let f = s.number() else { return false }
                let r = lastQuad.map { (2 * x - $0.0, 2 * y - $0.1) } ?? (x, y)
                quad(r.0, r.1, ox + e, oy + f)
                nextQuad = r
            case UInt8(ascii: "A"):
                guard let rx = s.number(), let ry = s.number(), let phi = s.number(), let large = s.flag(), let sweep = s.flag(), let e = s.number(), let f = s.number() else { return false }
                arc(rx, ry, phi, large, sweep, ox + e, oy + f)
            case UInt8(ascii: "Z"):
                close()
            default:
                return false
            }
            lastCubic = nextCubic
            lastQuad = nextQuad
        }
    }

    public mutating func arc(_ rx0: Double, _ ry0: Double, _ angle: Double, _ large: Bool, _ sweep: Bool, _ x2: Double, _ y2: Double) {
        let x1 = x, y1 = y
        if x1 == x2 && y1 == y2 { return }
        var rx = abs(rx0), ry = abs(ry0)
        if rx == 0 || ry == 0 { line(x2, y2); return }
        let phi = angle * .pi / 180
        let cphi = cos(phi), sphi = sin(phi)
        let dx2 = (x1 - x2) / 2, dy2 = (y1 - y2) / 2
        let x1p = cphi * dx2 + sphi * dy2
        let y1p = -sphi * dx2 + cphi * dy2
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let k = lambda.squareRoot()
            rx *= k
            ry *= k
        }
        let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        var coef = den > 0 ? max(0, num / den).squareRoot() : 0
        if large == sweep { coef = -coef }
        let cxp = coef * rx * y1p / ry
        let cyp = -coef * ry * x1p / rx
        let cx = cphi * cxp - sphi * cyp + (x1 + x2) / 2
        let cy = sphi * cxp + cphi * cyp + (y1 + y2) / 2
        func angleBetween(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry
        let theta1 = angleBetween(1, 0, ux, uy)
        var delta = angleBetween(ux, uy, vx, vy)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        guard delta.isFinite else { line(x2, y2); return }
        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(segments)
        let t = 4.0 / 3 * tan(step / 4)
        func map(_ px: Double, _ py: Double) -> (Double, Double) {
            (cx + rx * px * cphi - ry * py * sphi, cy + rx * px * sphi + ry * py * cphi)
        }
        var a = theta1
        for k in 0..<segments {
            let b = a + step
            let (ca, sa, cb, sb) = (cos(a), sin(a), cos(b), sin(b))
            let c1 = map(ca - t * sa, sa + t * ca)
            let c2 = map(cb + t * sb, sb - t * cb)
            let end = k == segments - 1 ? (x2, y2) : map(cb, sb)
            cubic(c1.0, c1.1, c2.0, c2.1, end.0, end.1)
            a = b
        }
    }
}
