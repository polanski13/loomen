import Foundation
import LoomCore

struct Spot {
    let main: Screen
    let inner: [String: Screen]

    func area(_ path: String) -> CGRect? {
        let mark = path.lastIndex(of: "/"), id = mark.map { String(path[path.index(after: $0)...]) } ?? path
        var slot = mark.map { String(path[..<$0]) }
        guard let start = slot.map({ inner[$0] }) ?? main, var area = start.area({ $0.style.id == id }) else { return nil }
        var left = inner.count
        while let name = slot {
            guard left > 0, let (owner, host) = owner(of: name) else { return nil }
            area = area.offsetBy(dx: host.minX, dy: host.minY)
            slot = owner
            left -= 1
        }
        return area
    }

    private func owner(of name: String) -> (slot: String?, host: CGRect)? {
        let holds = { (e: Element) in e.kind == .media && Painter.source(e) == name }
        if let host = main.area(holds) { return (nil, host) }
        for (slot, screen) in inner where slot != name {
            if let host = screen.area(holds) { return (slot, host) }
        }
        return nil
    }
}

extension Screen {
    func area(_ matches: (Element) -> Bool) -> CGRect? {
        guard let e = runtime.root.first(matches) else { return nil }
        let pose = window(e), near = pose.apply(0, 0), far = pose.apply(Double(e.frame.width), Double(e.frame.height))
        return CGRect(x: min(near.x, far.x), y: min(near.y, far.y), width: abs(far.x - near.x), height: abs(far.y - near.y))
    }
}
