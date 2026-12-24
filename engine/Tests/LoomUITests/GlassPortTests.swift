import AppKit
import XCTest
@testable import LoomCore
@testable import LoomUI

final class GlassPortTests: XCTestCase {
    private struct Case: Decodable {
        let name: String
        let lens: Bool
        let dark: Bool
        let scale: Double
        let lift: Double
        let region: [Int]
        let frame: [Double]
        let radius: Double
        let canvas: [Double]
    }

    func testDrawsTheCasesOfTheWebPort() throws {
        guard let folder = ProcessInfo.processInfo.environment["LOOM_GLASS_CASES"].map({ URL(fileURLWithPath: $0) }) else { throw XCTSkip("LOOM_GLASS_CASES names no folder") }
        guard #available(macOS 10.14, *), let pipelines = LoomMetalGlassPipelines.shared else { throw XCTSkip("Metal glass pipelines unavailable") }
        for item in try JSONDecoder().decode([Case].self, from: Data(contentsOf: folder.appendingPathComponent("cases.json"))) {
            let scene = try XCTUnwrap(scene(item)), plan = try XCTUnwrap(LoomMetalGlassGroup.plan(scene, pad: item.lens ? 4 : 8))
            XCTAssertEqual(plan.originPixels + [plan.width, plan.height], item.region, item.name)
            let backdrop = try texture(swapped(Data(contentsOf: folder.appendingPathComponent(item.name + ".back"))), plan, pipelines)
            let made = try XCTUnwrap(item.lens ? lens(item, plan, backdrop, pipelines) : pipelines.render(plan, backdrop: backdrop, overlay: nil, keepComposite: true), item.name)
            try swapped(pixels(made)).write(to: folder.appendingPathComponent(item.name + ".mac"))
        }
    }

    @available(macOS 10.14, *)
    private func scene(_ item: Case) -> MetalGlassScene? {
        guard !item.lens else {
            var scene = LoomGlassSegmentedScenes.lens(frame: CGRect(x: item.frame[0], y: item.frame[1], width: item.frame[2], height: item.frame[3]), canvas: item.canvas, scale: item.scale)
            scene?.renderOptions.targetGamma = 2.2
            return scene
        }
        var look = LoomMetalGlassLook()
        look.dark = item.dark
        var scene = look.recipe(smoothness: 8).scene(canvas: item.canvas, scale: item.scale, elements: [(item.frame, item.radius)])
        scene.renderOptions.targetGamma = 2.2
        return scene
    }

    @available(macOS 10.14, *)
    private func lens(_ item: Case, _ plan: LoomMetalGlassGroup.Plan, _ backdrop: MTLTexture, _ pipelines: LoomMetalGlassPipelines) -> MTLTexture? {
        let frame = CGRect(x: item.frame[0], y: item.frame[1], width: item.frame[2], height: item.frame[3])
        return pipelines.renderControl(plan, backdrop: backdrop, overlay: nil, keepComposite: true, content: { buffer, out in
            let saved = pipelines.gcOrigin
            pipelines.gcOrigin = [Float(plan.originPixels[0]), Float(plan.originPixels[1]), Float(item.scale)]
            defer { pipelines.gcOrigin = saved }
            let shade = LoomGlassVibrant(matrix: LoomGlassVibrant.offset(item.dark ? 0.08 : -0.08), opacity: 1 - item.lift, shape: (frame, Double(frame.height) / 2))
            if item.lift < 1, !pipelines.vibrant(buffer, out, shade, canvas: CGSize(width: item.canvas[0], height: item.canvas[1]), scale: item.scale, gamma: 2.2) { return false }
            guard item.lift > 0.001 else { return true }
            let source = MetalGlassPress.lensSourceSize(lens: CGRect(origin: .zero, size: frame.size), scale: item.scale)
            return pipelines.encode(plan, source: out, out: out, commandBuffer: buffer, foregroundAspect: Double(source.width / source.height), layerOpacity: item.lift)
        })
    }

    private func swapped(_ data: Data) -> Data {
        var bytes = [UInt8](data)
        for at in stride(from: 0, to: bytes.count, by: 4) { bytes.swapAt(at, at + 2) }
        return Data(bytes)
    }

    @available(macOS 10.14, *)
    private func texture(_ data: Data, _ plan: LoomMetalGlassGroup.Plan, _ pipelines: LoomMetalGlassPipelines) throws -> MTLTexture {
        let form = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: plan.width, height: plan.height, mipmapped: false)
        form.usage = [.shaderRead, .renderTarget]
        let made = try XCTUnwrap(pipelines.device.makeTexture(descriptor: form)), bytes = [UInt8](data)
        XCTAssertEqual(bytes.count, plan.width * plan.height * 4)
        made.replace(region: MTLRegionMake2D(0, 0, plan.width, plan.height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: plan.width * 4)
        return made
    }

    private func pixels(_ texture: MTLTexture) throws -> Data {
        let image = try XCTUnwrap(LoomShaders.readBack(texture)), width = image.width, height = image.height
        let data = try XCTUnwrap(image.dataProvider?.data as Data?), row = image.bytesPerRow
        XCTAssertEqual(image.bitsPerPixel, 32)
        return (0..<height).reduce(into: Data()) { $0.append(data.subdata(in: $1 * row..<$1 * row + width * 4)) }
    }
}
