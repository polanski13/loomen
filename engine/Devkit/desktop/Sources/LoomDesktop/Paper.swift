import Foundation
import LoomCore

enum Paper {
    static func kind(_ name: String) -> (color: String, title: String)? {
        let parts = name.split(separator: ":").map(String.init)
        guard parts.count == 2, parts[0] == "document" else { return nil }
        let title = parts[1].lowercased()
        switch title {
        case "ppt", "pptx", "pdf", "key": return ("red", title)
        case "xls", "xlsx", "csv": return ("green", title)
        case "zip", "rar", "gzip", "ai": return ("yellow", title)
        default: return ("blue", title)
        }
    }
}

extension Painter {
    func document(_ name: String, _ c: Canvas, _ rect: CGRect) -> Bool {
        guard let paper = Paper.kind(name), case let .vector(vector, _)? = images.art("document." + paper.color) else { return false }
        c.vector(vector, rect, current: Ink(1, 1, 1), tint: nil)
        let k = Double(rect.height) / 42
        let label = type.line(paper.title, Face(family: Palette.system, size: 12 * k, weight: 500), Ink(1, 1, 1), width: Double(rect.width) - 4 * k)
        c.text(label, x: Double(rect.minX), y: Double(rect.midY) - Double(label.size.height) / 2, width: Double(rect.width), align: .center)
        return true
    }
}
