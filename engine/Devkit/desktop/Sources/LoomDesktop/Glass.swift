import Foundation
import LoomCore
#if os(WASI) && !LOOM_RECORD
import CLoomHost

struct Glass {
    struct Look: Hashable {
        var dark = false
        var clear = false
        var tint: [Double]?
        var radius = 16.0
        var opacity = 1.0
    }

    struct Key: Hashable {
        let look: Look
        let frame: [Double]
        let screen: [Double]
        let scale: Double
    }

    static var ready: Bool { loom_web_glass([], 0) }

    private let origin: [Int]
    private let size: [Int]
    private let root: [Int]
    private var steps: [Float] = []
    private var count = 0
    private let lens: Bool

    init?(around scene: MetalGlassScene, pad: Double, lens: Bool = false) {
        self.lens = lens
        let k = scene.scale, union = scene.unionFrame, margin = scene.marginWidth + pad
        func low(_ at: Int) -> Int { max(0, Int(((union[at] - margin) * k).rounded(.down)) & ~1) }
        func high(_ at: Int) -> Int { min(Int((scene.canvas[at] * k).rounded()), Int(((union[at] + union[at + 2] + margin) * k).rounded(.up))) }
        origin = [low(0), low(1)]
        size = [high(0) - low(0), high(1) - low(1)]
        root = [0, 1].map { Int((scene.canvas[$0] * k).rounded()) }
        guard size.allSatisfy({ $0 > 0 && $0 <= 8192 }), size[0] * size[1] <= 16_777_216 else { return nil }
    }

    private func placed(_ scene: MetalGlassScene) -> MetalGlassScene {
        var scene = scene
        scene.originPx = origin.map(Double.init)
        return scene
    }

    mutating func lay(_ scene: MetalGlassScene, opacity: Double = 1, aspect: Double? = nil) {
        let plan = MetalGlassPyramidPlan(scene: scene), gamma = scene.renderOptions.targetGamma
        let tint = scene.tint.map { MetalGlassTintPacker.pack($0, gamma: gamma, offscreen8: true) } ?? []
        let fill = scene.contentFill.map { MetalGlassTintPacker.pack($0, gamma: gamma) } ?? []
        var front: [Float] = []
        if let f = scene.foreground {
            front = MetalGlassForegroundPacker.pack(f, scale: scene.scale, width: root[0], height: root[1])
            if let aspect, aspect > 0 {
                front[0] = Float(scene.scale / (aspect * Double(root[1])))
                front[3] = Float(scene.scale * aspect / Double(root[0]))
            }
        }
        var edge: [Float] = []
        if scene.renderOptions.drawRim, var rim = scene.rim, rim.opacity > 0 {
            rim.opacity *= opacity
            edge = MetalGlassRimPacker.pack(rim, gamma: gamma)
        }
        let numbers = plan.capOriginCanvas + plan.capSize + root + origin + plan.texCoordBase + plan.storedSize + plan.dst0
            + [plan.mips, scene.renderOptions.pyramidEdgeMode, plan.downsampleCapture ? 1 : 0, plan.yUp ? 1 : 0, plan.noBaseMip ? 1 : 0, plan.skipsPyramid ? 1 : 0, plan.captureHalf ? 1 : 0]
        steps += [1, Float(opacity), Float(plan.cpx)] + [tint.count, fill.count, front.count, edge.count].map(Float.init) + numbers.map(Float.init)
        steps += MetalGlassPacker.pack(scene: placed(scene), capture: plan.geometry) + tint + fill + front + edge
        count += 1
    }

    mutating func shade(_ scene: MetalGlassScene, by offset: Double, opacity: Double) {
        var values = [Float](repeating: 0, count: 36)
        for k in [0, 6, 12, 18] { values[k] = 1 }
        for k in [4, 9, 14] { values[k] = Float(offset) }
        (values[22], values[25]) = (1e6, Float(opacity))
        steps += [2] + MetalGlassPacker.pack(scene: placed(scene), capture: MetalGlassPyramidPlan(scene: scene).geometry) + values
        count += 1
    }

    var values: [Float] { (origin + size + [lens ? 1 : 0, count]).map(Float.init) + steps }

    static func paint(_ values: [Float]) -> Bool { loom_web_glass(values, UInt32(values.count)) }

    static func values(_ key: Key) -> [Float]? {
        let look = key.look, k = min(look.radius, min(key.frame[2], key.frame[3]) / 2)
        let tint = look.tint.map { MetalGlassTintRule.tint(color: $0, dark: look.dark, clear: look.clear, keyWindow: true) }
        let recipe = MetalGlassRecipe(dark: look.dark, style: look.clear ? .clear : .regular, keyWindow: true, interacting: false, tint: tint, smoothness: 8)
        let scene = recipe.scene(canvas: key.screen, scale: key.scale, elements: [(key.frame, k)])
        guard var glass = Glass(around: scene, pad: 8) else { return nil }
        glass.lay(scene, opacity: look.opacity)
        return glass.values
    }

    static func lens(_ frame: [Double], lift: Double, dark: Bool, screen: [Double], scale: Double) -> [Float]? {
        guard frame[2] >= 2, frame[3] >= 2 else { return nil }
        let scene = MetalGlassLens.scene(frame: frame, canvas: screen, scale: scale)
        guard var glass = Glass(around: scene, pad: 4, lens: true) else { return nil }
        if lift < 1 { glass.shade(scene, by: dark ? 0.08 : -0.08, opacity: 1 - lift) }
        if lift > 0.001 {
            let source = MetalGlassPress.lensSourceSize(lens: CGRect(x: 0, y: 0, width: frame[2], height: frame[3]), scale: scale)
            glass.lay(scene, opacity: lift, aspect: Double(source.width / source.height))
        }
        return glass.values
    }
}
#endif
