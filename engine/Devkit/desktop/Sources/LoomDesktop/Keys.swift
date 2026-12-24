import LoomCore

extension Screen {
    private static let routes = [
        "left": "left", "right": "right", "up": "up", "down": "down", "home": "home", "end": "end", "escape": "escape", "space": "space",
        "pageup": "pageUp", "pagedown": "pageDown", "enter": "return", "backspace": "delete", "delete": "forwardDelete",
    ]

    func routed(_ name: String, _ modifiers: UInt32) -> Bool {
        guard routesKeys, let name = Self.routes[name], runtime.document.handlers.contains(where: { $0.name == "key" }) else { return false }
        let held: [(UInt32, Value)] = [(1, "shift"), (8, "cmd"), (4, "option"), (2, "ctrl")]
        return send("key", [.string(name), .list(held.filter { modifiers & $0.0 != 0 }.map(\.1)), .bool(modifiers & 32 != 0)])
    }
}
