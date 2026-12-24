import Foundation
import LoomCore

typealias Lanes = SIMD4<Double>

struct Look: Equatable {
    enum Part: CaseIterable { case frame, pose, tone, corners, fill, edge, trim }

    var frame: Lanes
    var pose: Lanes
    var tone: Lanes
    var corners: Lanes
    var fill: Lanes
    var edge: Lanes
    var trim: Lanes
    var pivot: SIMD2<Double>

    init(_ e: Element, _ radii: Radii, fill ink: Ink?, edge border: Ink?) {
        let s = e.style
        frame = Lanes(Double(e.frame.minX), Double(e.frame.minY), Double(e.frame.width), Double(e.frame.height))
        pose = Lanes(Double(s.offsetX), Double(s.offsetY), Double(s.scale * s.scaleX) * (s.flipsForRightToLeft ? -1 : 1), Double(s.scale * s.scaleY))
        tone = Lanes(Double(s.opacity), Double(s.rotation), Double(s.borderWidth), Double(s.value))
        corners = Lanes(radii.tl, radii.tr, radii.br, radii.bl)
        fill = Look.lanes(ink)
        edge = Look.lanes(border)
        trim = Trim.lanes(s.stroke)
        pivot = Pivot.of(e)
    }

    subscript(part: Part) -> Lanes {
        get {
            switch part {
            case .frame: return frame
            case .pose: return pose
            case .tone: return tone
            case .corners: return corners
            case .fill: return fill
            case .edge: return edge
            case .trim: return trim
            }
        }
        set {
            switch part {
            case .frame: frame = newValue
            case .pose: pose = newValue
            case .tone: tone = newValue
            case .corners: corners = newValue
            case .fill: fill = newValue
            case .edge: edge = newValue
            case .trim: trim = newValue
            }
        }
    }

    var size: CGSize { CGSize(width: max(0, frame.z), height: max(0, frame.w)) }
    var radii: Radii {
        var made = Radii()
        (made.tl, made.tr, made.br, made.bl) = (corners.x, corners.y, corners.z, corners.w)
        return made.clamped(size)
    }

    private static func lanes(_ ink: Ink?) -> Lanes { ink.map { Lanes($0.r * $0.a, $0.g * $0.a, $0.b * $0.a, $0.a) } ?? Lanes() }

    static func ink(_ lanes: Lanes) -> Ink? {
        let a = min(1, lanes.w)
        return a > 0.0005 ? Ink(lanes.x / a, lanes.y / a, lanes.z / a, a) : nil
    }

    func transform(_ extra: Extra) -> Affine {
        let place = Affine.translation(frame.x + extra.dx, frame.y + extra.dy)
        let sx = pose.z * extra.scale, sy = pose.w * extra.scale
        guard sx != 1 || sy != 1 || tone.y != 0 || pose.x != 0 || pose.y != 0 else { return place }
        let moved = Lanes(frame.x + extra.dx, frame.y + extra.dy, frame.z, frame.w)
        return Pivot.place(pivot, moved, rotation: tone.y, scale: (sx, sy), offset: (pose.x, pose.y))
    }
}

struct Extra: Equatable {
    var opacity = 1.0, scale = 1.0, dx = 0.0, dy = 0.0
}

struct Track {
    enum Target: Equatable {
        case part(Look.Part)
        case fade, grow, drift, press
    }

    let target: Target
    var from: Lanes
    var to: Lanes
    let start: Double
    let curve: LoomCurve
    var holds = false

    var end: Double { start + curve.delay + curve.duration }

    func value(at time: Double) -> Lanes {
        let p = curve.progress(at: time - start)
        return p == 1 ? to : from + (to - from) * p
    }
}
