// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LoomCompile",
    products: [.executable(name: "LoomCompile", targets: ["LoomCompile"])],
    dependencies: [.package(name: "Loom", path: "../..")],
    targets: [
        .executableTarget(
            name: "LoomCompile",
            dependencies: [.product(name: "LoomCore", package: "Loom"), .product(name: "LoomFoundation", package: "Loom"), .product(name: "LoomCompiler", package: "Loom")],
            swiftSettings: [.unsafeFlags(["-module-alias", "Foundation=LoomFoundation", "-Osize", "-parse-as-library", "-Xfrontend", "-disable-reflection-metadata", "-Xfrontend", "-disable-implicit-string-processing-module-import"])],
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-mexec-model=reactor", "-Xlinker", "-z", "-Xlinker", "stack-size=8388608", "-Xlinker", "--stack-first", "-Xlinker", "--global-base=8388608", "-Xlinker", "--emit-relocs"])]
        )
    ]
)
