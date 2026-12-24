import CLoomHost
import Foundation
import LoomCore

final class Images {
    enum Art {
        case vector(LoomVector, Icon)
        case bitmap(UInt32, scale: Double)
    }

    struct Plate {
        let shape: String
        let color: ColorRef
        let inset: Double
        let side: Double

        init?(_ text: String) {
            let parts = text.split(separator: ":").map(String.init)
            guard parts.count == 4, let color = ColorRef(string: parts[1]), let inset = Double(parts[2]), let side = Double(parts[3]), side > 0 else { return nil }
            (shape, self.color, self.inset, self.side) = (parts[0], color, inset, side)
        }
    }

    struct Icon {
        var file: String
        var tint: String?
        var plate: String?
        var flip: Bool?
        var mirror: Bool?
        var zoom: Double?

        var base: Plate? { plate.flatMap(Plate.init) }

        init(file: String, tint: String? = nil, plate: String? = nil, flip: Bool? = nil, mirror: Bool? = nil, zoom: Double? = nil) {
            (self.file, self.tint, self.plate, self.flip, self.mirror, self.zoom) = (file, tint, plate, flip, mirror, zoom)
        }

        init?(_ line: ArraySlice<UInt8>) {
            let parts = Table.parts(line, 9)
            guard parts.count == 6 else { return nil }
            let flags = parts[3...4].map { $0.first.map { $0 == 49 } }
            self.init(file: Table.text(parts[0]), tint: Table.filled(parts[1]), plate: Table.filled(parts[2]), flip: flags[0], mirror: flags[1],
                      zoom: Table.filled(parts[5]).flatMap(Double.init))
        }
    }

    private let folder: URL?
    private let icons: Index<Icon>
    private let mediaFolder: URL?
    private let media: Index<String>
    private var arts: [String: Art?] = [:]
    private var handles: [String: UInt32] = [:]
    private var paths: [String: LoomVector?] = [:]
    let bitmapScale = 2.0

    private static var icons = Shelf<Index<Icon>>()
    private static var media = Shelf<Index<String>>()

    init(icons folder: URL?, media: URL?) throws {
        self.folder = folder
        let index = folder?.appendingPathComponent("icons.json")
        if let index, FileManager.default.fileExists(atPath: index.path) {
            icons = try Self.icons.take(index) {
                #if LOOM_PLAYER
                if let table = try Table(beside: index) { return Index(table) { Icon($0) } }
                #endif
                return Index(try Value.file(index).mapValues { entry in
                    let entry = entry.fields ?? [:]
                    return Icon(file: entry["file"]?.asString ?? "", tint: entry["tint"]?.asString, plate: entry["plate"]?.asString, flip: entry["flip"]?.asFlag,
                                mirror: entry["mirror"]?.asFlag, zoom: entry["zoom"]?.asDouble)
                })
            }
        } else {
            icons = Index()
        }
        mediaFolder = media?.deletingLastPathComponent()
        self.media = try media.map { file in
            try Self.media.take(file) {
                #if LOOM_PLAYER
                if let table = try Table(beside: file) { return Index(table, Table.text) }
                #endif
                return Index(try Value.file(file).compactMapValues(\.asString))
            }
        } ?? Index()
    }

    private func open(_ url: URL) -> UInt32 {
        if let known = handles[url.path] { return known }
        let id = loom_image_open(url.path)
        handles[url.path] = id
        return id
    }

    func art(_ name: String) -> Art? {
        if let known = arts[name] { return known }
        let made = load(name)
        if made == nil { Log.missing("image", name) }
        arts[name] = .some(made)
        return made
    }

    private func load(_ name: String) -> Art? {
        if let file = lookup(name) { return .bitmap(open(file), scale: 1) }
        if let mark = name.firstIndex(of: "|"), !name[..<mark].contains(":") { return art(String(name[name.index(after: mark)...])) }
        guard let folder else { return nil }
        let entry = icons[name] ?? icons.family(name) ?? Self.named(name)
        let file = folder.appendingPathComponent(entry.file).standardizedFileURL
        guard file.path.hasPrefix(folder.standardizedFileURL.path + "/"), FileManager.default.fileExists(atPath: file.path) else { return nil }
        guard file.pathExtension == "svg" else { return .bitmap(open(file), scale: bitmapScale) }
        do {
            return .vector(try Compiled.vector(file), entry)
        } catch {
            Log.warn("\(file.lastPathComponent): \(text(error))")
            return nil
        }
    }

    private static func named(_ name: String) -> Icon {
        let parts = name.split(separator: ":").map(String.init)
        if parts.count > 1, parts[0] == "theme" {
            return Icon(file: parts[1] + ".svg", tint: parts.count > 2 ? parts[2] + (parts.count > 3 ? "@" + parts[3] : "") : nil)
        }
        if parts.count > 3, parts[0] == "symbol" { return Icon(file: "symbol." + parts[1] + ".svg", tint: parts[3] == "gray" ? "secondary" : parts[3]) }
        return Icon(file: (name.hasPrefix("icon.") ? String(name.dropFirst(5)) : name) + ".svg")
    }

    private func lookup(_ name: String) -> URL? {
        guard let mediaFolder, !name.isEmpty else { return nil }
        if name.hasPrefix("lottie:") {
            return media["lottie:" + (name.split(separator: ":").dropFirst().first ?? "")].map { mediaFolder.appendingPathComponent($0) }
        }
        let file = media[name] ?? media.family(name)
        return file.map { mediaFolder.appendingPathComponent($0) }
    }

    func picture(_ name: String) -> UInt32? { lookup(name).map(open) }

    func size(_ name: String) -> CGSize? {
        switch art(name) {
        case let .vector(vector, icon)?:
            if let base = icon.base { return CGSize(width: base.side, height: base.side) }
            let zoom = CGFloat(icon.zoom ?? 1)
            return CGSize(width: vector.size.width * zoom, height: vector.size.height * zoom)
        case let .bitmap(id, scale)?:
            guard loom_image_state(id) == 1 else { return nil }
            return CGSize(width: Double(loom_image_width(id)) / scale, height: Double(loom_image_height(id)) / scale)
        case nil: return nil
        }
    }

    func path(_ data: String) -> LoomVector? {
        if let known = paths[data] { return known }
        let made = Compiled.path(data)
        if paths.count > 512 { paths.removeAll() }
        paths[data] = .some(made)
        return made
    }
}
