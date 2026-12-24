#if LOOM_RECORD
import Foundation
import LoomCore
#if canImport(Dispatch)
import Dispatch
#endif

@main
enum Record {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        #if !LOOM_PLAYER
        if arguments.first == "--pack" { return try pack(arguments[1], screens: arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }) }
        #endif
        let screen = try Screen(Options(arguments))
        screen.clock.uptime = { 0 }
        screen.emitted = { name, arguments in
            print("event \(name) \(arguments.map(\.text).joined(separator: " "))")
            return true
        }
        let size = CGSize(width: screen.initialSize.width, height: screen.initialSize.height)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let steps: [(String, () -> Void)] = [
            ("open", {}),
            ("hover", { screen.move(center, held: false) }),
            ("press", { screen.down(center, button: 0, clicks: 1, modifiers: 0) }),
            ("release", { screen.up(center, button: 0, clicks: 1, modifiers: 0) }),
            ("scroll", { screen.scroll(center, dx: 0, dy: -180, precise: true) }),
            ("leave", { screen.exit() }),
        ]
        var time = 0.0
        for (name, act) in steps {
            act()
            for part in 0..<2 {
                settle()
                print("frame \(name) \(part)")
                screen.frame(size, scale: 2, time: time)
                time += 0.25
            }
        }
    }

    #if !LOOM_PLAYER
    private static func pack(_ output: String, screens: [URL]) throws {
        let output = URL(fileURLWithPath: output), manager = FileManager.default
        func write(_ data: Data, _ folder: String, _ name: String) throws {
            let folder = output.appendingPathComponent(folder)
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(name + ".bin"))
        }
        for file in screens {
            let options = try Options([file.path])
            try write(Compiled.document(file.standardizedFileURL.resolvingSymlinksInPath(), prelude: Prelude.cached(options.prelude)).encoded(), "fixtures", file.lastPathComponent)
            guard let icons = options.icons, !manager.fileExists(atPath: output.appendingPathComponent("assets/icons").path) else { continue }
            for icon in try manager.contentsOfDirectory(at: icons, includingPropertiesForKeys: nil) where icon.pathExtension == "svg" {
                try write(Data(Compiled.vector(icon).encoded()), "assets/icons", icon.lastPathComponent)
            }
        }
    }
    #endif

    private static func settle() {
        #if canImport(Dispatch)
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        #else
        DispatchQueue.main.drain()
        #endif
    }
}
#endif
