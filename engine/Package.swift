// swift-tools-version:5.9
import PackageDescription
import Foundation

let benchSettings: [SwiftSetting] = ProcessInfo.processInfo.environment["LOOM_BENCH"] == "1" ? [.define("LOOM_BENCH"), .define("LOOM_TEST_CLOCK")] : []

let package = Package(
    name: "Loom",
    platforms: [.macOS(.v10_13), .iOS(.v15)],
    products: [
        .library(name: "LoomBenchScenes", targets: ["LoomBenchScenes"]),
        .library(name: "LoomBenchSupport", targets: ["LoomBenchSupport"]),
        .library(name: "LoomCore", targets: ["LoomCore"]),
        .library(name: "LoomCoreShared", targets: ["LoomCore"]),
        .library(name: "LoomCompiler", targets: ["LoomCompiler"]),
        .library(name: "LoomGlassHosting", targets: ["LoomGlassHosting"]),
        .library(name: "LoomUI", targets: ["LoomUI"]),
        .library(name: "LoomUIShared", targets: ["LoomUI"]),
        .library(name: "LoomNavigation", targets: ["LoomNavigation"]),
        .library(name: "LoomCoreAnimation", targets: ["LoomCoreAnimation"]),
        .library(name: "LoomCoreAnimationCA", targets: ["LoomCoreAnimationCA"]),
        .library(name: "LoomGeometry", type: .static, targets: ["LoomGeometry"]),
        .library(name: "LoomTools", targets: ["LoomTools"]),
        .library(name: "LoomGalleryDemos", targets: ["LoomGalleryDemos"]),
        .library(name: "LoomCommandLine", targets: ["LoomCommandLine"]),
        .library(name: "Loom2D", targets: ["Loom2D"]),
        .library(name: "LoomModelPayload", targets: ["LoomModelPayload"]),
        .library(name: "LoomWireBytes", targets: ["LoomWireBytes"]),
        .library(name: "LoomAssetWire", targets: ["LoomAssetWire"]),
        .library(name: "LoomPayloadTransport", targets: ["LoomPayloadTransport"]),
        .library(name: "LoomAssetClient", targets: ["LoomAssetClient"]),
        .library(name: "LoomAssetCore", targets: ["LoomAssetCore"]),
        .library(name: "LoomAssetServer", targets: ["LoomAssetServer"]),
        .library(name: "LoomCMSVerifierServer", targets: ["LoomCMSVerifierServer"]),
        .library(name: "Loom3D", targets: ["Loom3D"]),
        .library(name: "LoomGLTF", targets: ["LoomGLTF"]),
        .library(name: "Loom3DPhysics", targets: ["Loom3DPhysics"]),
        .library(name: "LoomGame", targets: ["LoomGame"]),
        .library(name: "LoomAudioPayload", targets: ["LoomAudioPayload"]),
        .library(name: "LoomAudio", targets: ["LoomAudio"]),
        .executable(name: "loomc", targets: ["loomc"]),
    ],
    targets: [
        .target(name: "LoomBenchSupport", swiftSettings: benchSettings),
        .target(name: "LoomPortableSIMD"),
        .target(name: "LoomSIMD", dependencies: ["LoomPortableSIMD"]),
        .target(name: "LoomGeometry"),
        .target(name: "LoomCoreAnimation", dependencies: ["LoomGeometry"]),
        .target(name: "LoomCoreAnimationCA", dependencies: ["LoomCoreAnimation"]),
        .target(name: "LoomAtomic"),
        .target(name: "LoomGame", dependencies: ["LoomSIMD"]),
        .target(name: "LoomTiledImport", dependencies: ["LoomSIMD", "LoomGame", "LoomWireBytes"], linkerSettings: [.linkedLibrary("z", .when(platforms: [.macOS]))]),
        .target(name: "LoomCore", dependencies: ["LoomCoreAnimation", "LoomGeometry", "LoomSIMD", "LoomGame", "LoomWireBytes"]),
        .target(name: "LoomCompiler", dependencies: ["LoomGeometry", "LoomCore", "LoomGame", "LoomTiledImport"], resources: [.copy("Docs")]),
        .executableTarget(name: "loom-plans", dependencies: ["LoomCompiler", "LoomCore"]),
        .plugin(name: "LoomPlans", capability: .buildTool(), dependencies: ["loom-plans"]),
        .target(name: "LoomLayoutPlans", dependencies: ["LoomCore"], exclude: ["Plans"], plugins: [.plugin(name: "LoomPlans")]),
        .target(name: "LoomGlassHosting"),
        .target(name: "LoomUI", dependencies: ["LoomCoreAnimation", "LoomCoreAnimationCA", "LoomGlassHosting", "LoomSIMD", "LoomCore", "LoomAtomic", "LoomNavigation", "LoomGeometry", "LoomLayoutPlans", "LoomWireBytes"], swiftSettings: benchSettings),
        .target(name: "LoomNavigation", dependencies: ["LoomCoreAnimation", "LoomCore", "LoomLayoutPlans"]),
        .target(name: "Loom2DAtomics"),
        .target(name: "LoomWorkers", dependencies: ["Loom2DAtomics"]),
        .target(name: "LoomDeformables", dependencies: ["LoomSIMD"]),
        .target(name: "Loom2D", dependencies: ["LoomSIMD", "LoomCore", "LoomUI", "LoomWorkers", "LoomDeformables", "LoomGame"]),
        .target(name: "LoomWireBytes"),
        .target(name: "LoomAssetWire", dependencies: ["LoomWireBytes"]),
        .target(name: "LoomPayloadTransport", dependencies: ["LoomWireBytes"]),
        .target(name: "LoomAssetClient", dependencies: ["LoomAssetWire", "LoomCore"]),
        .target(name: "LoomServiceSandbox", linkerSettings: [.linkedFramework("Security")]),
        .target(name: "LoomAssetCore", dependencies: ["LoomAssetWire", "LoomWireBytes"], linkerSettings: [.linkedLibrary("z", .when(platforms: [.macOS]))]),
        .target(name: "LoomAssetServer", dependencies: ["LoomAssetCore", "LoomAssetWire", "LoomServiceSandbox"]),
        .target(name: "LoomCMSVerifierServer", dependencies: ["LoomAssetWire", "LoomServiceSandbox"], linkerSettings: [.linkedFramework("Security")]),
        .target(name: "LoomModelPayload", dependencies: ["LoomSIMD", "LoomWireBytes"]),
        .target(name: "Loom3D", dependencies: ["LoomWireBytes", "LoomSIMD", "LoomCore", "LoomUI", "Loom3DPhysics", "LoomModelPayload", "LoomDeformables", "LoomGame"]),
        .target(name: "LoomGLTF", dependencies: ["LoomSIMD", "LoomModelPayload", "LoomWireBytes"]),
        .target(name: "LoomAudioPayload", dependencies: ["LoomWireBytes"]),
        .target(name: "LoomAudio", dependencies: ["LoomSIMD", "LoomCore", "LoomUI", "LoomAudioPayload"], linkerSettings: [.linkedFramework("AVFoundation")]),
        .target(name: "Loom3DPhysics", dependencies: ["LoomSIMD", "LoomWorkers"]),
        .target(name: "LoomTools", dependencies: ["LoomCore", "LoomCompiler", "LoomUI", "LoomBenchSupport", "LoomAssetClient", "LoomAssetWire"], swiftSettings: benchSettings),
        .target(name: "LoomGalleryDemos", dependencies: ["LoomCore", "LoomCompiler", "LoomUI", "LoomTools"],
                resources: [.copy("Resources/message-finder.loom"), .copy("Resources/message-finder-mask.png")]),
        .target(name: "LoomFuzz", dependencies: ["LoomWireBytes", "LoomSIMD", "LoomCore", "LoomCompiler", "LoomUI", "LoomModelPayload", "LoomAudioPayload", "Loom3D", "LoomGLTF"]),
        .target(name: "LoomCommandLine", dependencies: ["LoomCompiler", "LoomCore", "LoomUI", "LoomTools", "LoomFuzz"]),
        .executableTarget(name: "loomc", dependencies: ["LoomCommandLine"]),
        .executableTarget(name: "loombench", dependencies: ["LoomCoreAnimation", "LoomCoreAnimationCA", "LoomCompiler", "LoomCore", "LoomUI", "LoomBenchSupport"]),
        .target(name: "LoomBenchScenes", dependencies: ["LoomCompiler", "LoomCore"], path: "Benchmarks/LoomLayoutBench/Scenes", resources: [.copy("Scenarios")]),
        .target(name: "LoomLayoutBenchCore", dependencies: ["LoomBenchScenes", "LoomBenchSupport", "LoomCompiler", "LoomCore", "LoomUI"], path: "Benchmarks/LoomLayoutBench/Sources"),
        .executableTarget(name: "LoomLayoutBench", dependencies: ["LoomLayoutBenchCore"], path: "Benchmarks/LoomLayoutBench/Runner"),
        .executableTarget(name: "loom2dbench", dependencies: ["LoomBenchSupport", "Loom2D", "LoomCompiler", "LoomCore", "LoomUI"]),
        .executableTarget(name: "loom3dphysbench", dependencies: ["LoomBenchSupport", "Loom3DPhysics"]),
        .testTarget(name: "LoomLayoutBenchTests", dependencies: ["LoomBenchScenes", "LoomLayoutBench", "LoomLayoutBenchCore"], path: "Benchmarks/LoomLayoutBench/Tests"),
        .testTarget(name: "Loom2DTests", dependencies: ["LoomDeformables", "LoomGame", "Loom2D", "LoomCore", "LoomCompiler", "LoomUI", "LoomTools", "LoomGalleryDemos"]),
        .testTarget(name: "Loom3DTests", dependencies: ["LoomTools", "LoomGalleryDemos", "LoomGLTF", "LoomGame", "LoomDeformables", "Loom3D", "Loom3DPhysics", "Loom2D", "LoomCore", "LoomCompiler", "LoomUI", "LoomModelPayload"]),
        .testTarget(name: "LoomGLTFTests", dependencies: ["LoomGLTF", "LoomModelPayload", "Loom3D"]),
        .executableTarget(name: "loomaudiobench", dependencies: ["LoomAudio", "LoomAudioPayload", "LoomUI"]),
        .testTarget(name: "LoomAudioPayloadTests", dependencies: ["LoomAudioPayload"]),
        .testTarget(name: "LoomAudioTests", dependencies: ["LoomAudio", "LoomAudioPayload", "LoomCore", "LoomCompiler", "LoomUI"]),
        .testTarget(name: "Loom3DPhysicsTests", dependencies: ["Loom3DPhysics", "LoomSIMD"]),
        .testTarget(name: "LoomAssetTests", dependencies: ["LoomAssetCore", "LoomAssetServer", "LoomAssetClient", "LoomAssetWire", "LoomPayloadTransport", "LoomCMSVerifierServer"]),
        .testTarget(name: "LoomGameTests", dependencies: ["LoomGame", "LoomBenchSupport", "LoomTiledImport"]),
        .testTarget(name: "LoomTests", dependencies: ["LoomCoreAnimation", "LoomCore", "LoomCompiler", "LoomGeometry", "LoomTools", "LoomModelPayload", "LoomPortableSIMD", "LoomSIMD"]),
        .testTarget(name: "LoomUITests", dependencies: ["LoomCoreAnimation", "LoomCoreAnimationCA", "LoomCore", "LoomCompiler", "LoomUI", "LoomNavigation", "LoomTools", "LoomFuzz"]),
    ]
)

#if os(macOS)
let portableOnly = ProcessInfo.processInfo.environment["LOOM_PORTABLE"] == "1"
#else
let portableOnly = true
#endif

if portableOnly {
    #if os(Linux)
    let linuxTargets: Set<String> = ["LoomAssetWire", "LoomAssetCore", "LoomAssetClient", "Loom2DAtomics", "LoomWorkers", "Loom3DPhysics", "Loom3DPhysicsTests"]
    #else
    let linuxTargets: Set<String> = []
    #endif
    let portableTargets = linuxTargets.union(["LoomPortableSIMD", "LoomSIMD", "LoomGeometry", "LoomCoreAnimation", "LoomGame", "LoomWireBytes", "LoomAudioPayload", "LoomAudioPayloadTests", "LoomModelPayload", "LoomGLTF", "LoomTiledImport", "LoomCore", "LoomCompiler", "LoomBenchScenes"])
    let threadedTests = ProcessInfo.processInfo.environment["LOOM_WEB"] == nil ? [] : ["CommandOutputFileTests.swift", "ListMergeThreadStressTests.swift"]
    package.targets = package.targets.filter { portableTargets.contains($0.name) }
    package.targets.append(.testTarget(name: "LoomTests", dependencies: ["LoomCoreAnimation", "LoomCore", "LoomCompiler", "LoomGeometry", "LoomGame", "LoomModelPayload", "LoomPortableSIMD", "LoomSIMD"],
                                       exclude: threadedTests))
    package.products = package.products.filter { portableTargets.contains($0.name) }
    #if os(Linux)
    package.targets.first { $0.name == "LoomAssetCore" }?.dependencies.append("LoomZlib")
    package.targets.append(.systemLibrary(name: "LoomZlib"))
    package.targets.append(.testTarget(name: "LoomAssetTests", dependencies: ["LoomAssetCore", "LoomAssetClient", "LoomAssetWire"],
                                       exclude: ["AssetPagingTests.swift", "AssetServiceTests.swift", "CMSSignerRecordTests.swift"]))
    #endif
}

if ProcessInfo.processInfo.environment["LOOM_PLAYER"] != nil {
    let compiler = ProcessInfo.processInfo.environment["LOOM_COMPILER"] != nil
    let small = ["-Osize", "-Xfrontend", "-disable-implicit-string-processing-module-import"] + (compiler ? [] : ["-Xfrontend", "-disable-reflection-metadata"])
    let core: Set<String> = ["LoomPortableSIMD", "LoomSIMD", "LoomGeometry", "LoomCoreAnimation", "LoomGame", "LoomWireBytes", "LoomCore"]
    let parts = compiler ? core.union(["LoomCompiler"]) : core
    package.targets = package.targets.filter { parts.contains($0.name) }
    for target in package.targets {
        target.dependencies.append("LoomFoundation")
        target.swiftSettings = [.define("LOOM_PLAYER"), .unsafeFlags(["-module-alias", "Foundation=LoomFoundation"] + small)]
    }
    package.targets.first { $0.name == "LoomCore" }?.exclude = ["InspectionSymbols.swift", "ScreenHeader.swift"]
    package.targets.append(.target(name: "LoomFoundation", swiftSettings: [.enableExperimentalFeature("Lifetimes"), .enableExperimentalFeature("Extern"), .unsafeFlags(small)]))
    package.products = (["LoomCore", "LoomFoundation"] + (compiler ? ["LoomCompiler"] : [])).map { .library(name: $0, targets: [$0]) }
    if let target = package.targets.first(where: { $0.name == "LoomCompiler" }) {
        target.resources = nil
        target.dependencies = ["LoomGeometry", "LoomCore", "LoomGame", "LoomFoundation"]
        target.exclude = ["Docs", "DocCatalog.swift", "Completion.swift", "LanguageCompletion.swift", "CompletionIndex.swift", "DocIndex.swift", "DocIndexSources.swift", "Docs.swift", "DocsLookup.swift", "Formatter.swift", "ScreenBuild.swift", "ShaderBuild.swift", "StructuralEditing.swift", "ElementSource.swift"]
    }
}
