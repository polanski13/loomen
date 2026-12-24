import Foundation
import LoomCore

enum Pivot {
    static let center = SIMD2(0.5, 0.5)

    static func unit(_ value: Value) -> SIMD2<Double> {
        if let point = value.fields {
            func part(_ name: String) -> Double { point[name]?.asDouble.flatMap { $0.isFinite ? $0 : nil } ?? 0.5 }
            return SIMD2(part("x"), part("y"))
        }
        switch value.text {
        case "leading": return SIMD2(0, 0.5)
        case "trailing": return SIMD2(1, 0.5)
        case "top": return SIMD2(0.5, 0)
        case "bottom": return SIMD2(0.5, 1)
        case "topLeading": return SIMD2(0, 0)
        case "topTrailing": return SIMD2(1, 0)
        case "bottomLeading": return SIMD2(0, 1)
        case "bottomTrailing": return SIMD2(1, 1)
        default: return center
        }
    }

    static func of(_ e: Element) -> SIMD2<Double> {
        let anchor = e.style.anchor
        return anchor == .null || e.kind.isScroll ? center : unit(anchor)
    }

    static func place(_ pivot: SIMD2<Double>, _ frame: Lanes, rotation: Double, scale: (x: Double, y: Double), offset: (x: Double, y: Double)) -> Affine {
        let x = frame.z * pivot.x, y = frame.w * pivot.y
        return Affine.translation(-x, -y).then(.rotation(rotation * .pi / 180)).then(.scale(scale.x, scale.y)).then(.translation(x + offset.x + frame.x, y + offset.y + frame.y))
    }
}
