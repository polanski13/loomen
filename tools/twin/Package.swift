// swift-tools-version:5.9
import PackageDescription

let package = Package(name: "Twin", dependencies: [.package(name: "Loom", path: "../../engine")], targets: [
    .executableTarget(name: "Twin", dependencies: [.product(name: "LoomFoundation", package: "Loom")], swiftSettings: [
        .unsafeFlags(["-module-alias", "Foundation=LoomFoundation", "-Xfrontend", "-disable-implicit-string-processing-module-import"]),
    ]),
])
