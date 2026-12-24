#if os(WASI) && !LOOM_RECORD
import CLoomHost
import Foundation
import LoomCore

@main
enum Web {
    static var screen: Screen?
    static var inner: [String: Screen] = [:]

    static func main() {}

    static func input() -> String {
        String(decoding: (0..<loom_web_input_length()).map(loom_web_input_byte), as: UTF8.self)
    }

    static func report(_ message: String) { loom_web_event("log", message) }

    private static func make(_ arguments: [String], as path: String) throws -> Screen {
        let made = try Screen(Options(arguments))
        made.emitted = { name, args in
            loom_web_event(path + name, args.map { $0.text }.joined(separator: "\n"))
            return true
        }
        made.observe { name, args in loom_web_event("call " + path + name, args.map { $0.asList == nil && $0.fields == nil ? $0.text : $0.json }.joined(separator: "\n")) }
        made.mock.waiting = { question in
            loom_web_event("ask " + path + question.name, Value.record(["args": .list(question.args), "replies": .bool(question.replies), "id": .int(question.id)]).json)
        }
        made.embedded = { inner[$0] }
        return made
    }

    static func open(_ arguments: [String]) -> Bool {
        do {
            let parts = arguments.split(separator: "--embed", omittingEmptySubsequences: false).map(Array.init)
            var found: [String: Screen] = [:]
            for part in parts.dropFirst() {
                guard part.count > 1, found[part[0]] == nil else { throw Failure("--embed needs a new name and a screen") }
                found[part[0]] = try make(Array(part.dropFirst()), as: part[0] + "/")
            }
            screen = try make(parts[0], as: "")
            inner = found
            loom_host_redraw()
            return true
        } catch {
            report(text(error))
            return false
        }
    }

    static func reload(_ arguments: [String]) -> Bool {
        guard let old = screen else { return open(arguments) }
        do {
            let made = try make(arguments, as: "")
            made.take(over: old)
            screen = made
            loom_host_redraw()
            return true
        } catch {
            report(text(error))
            return false
        }
    }

    static func find(_ path: String) -> (screen: Screen, name: String)? {
        guard let mark = path.lastIndex(of: "/") else { return screen.map { ($0, path) } }
        return inner[String(path[..<mark])].map { ($0, String(path[path.index(after: mark)...])) }
    }

    static func message() -> (screen: Screen, name: String, value: Value)? {
        let parts = input().split(separator: "\n", maxSplits: 1).map(String.init)
        guard parts.count == 2, let (screen, name) = find(parts[0]),
              let value = LoomJSON.decodeUTF8(Data(parts[1].utf8), maxBytes: 16 << 20, maxNodes: 500_000, maxDepth: 48) else { return nil }
        return (screen, name, value)
    }
}

private func range(_ start: UInt32, _ end: UInt32) -> Range<Int>? { start == .max || end < start ? nil : Int(start)..<Int(end) }

@_expose(wasm, "loom_web_open")
@_cdecl("loom_web_open")
public func webOpen() -> Bool {
    Web.open(Web.input().split(separator: "\n").map(String.init))
}

@_expose(wasm, "loom_web_reload")
@_cdecl("loom_web_reload")
public func webReload() -> Bool {
    Web.reload(Web.input().split(separator: "\n").map(String.init))
}

@_expose(wasm, "loom_web_dress")
@_cdecl("loom_web_dress")
public func webDress() {
    let theme = Web.input()
    do {
        try Web.screen?.dress(theme)
        for screen in Web.inner.values { try screen.dress(theme) }
    } catch { Web.report(text(error)) }
}

@_expose(wasm, "loom_web_set")
@_cdecl("loom_web_set")
public func webSet(_ animation: Double) -> Bool {
    guard let (screen, name, value) = Web.message() else { return false }
    screen.give(name, value, over: animation)
    return true
}

@_expose(wasm, "loom_web_amend")
@_cdecl("loom_web_amend")
public func webAmend(_ animation: Double) -> Bool {
    guard let (screen, name, edit) = Web.message() else { return false }
    return screen.amend(name, edit, over: animation)
}

@_expose(wasm, "loom_web_call")
@_cdecl("loom_web_call")
public func webCall() -> Bool {
    guard let (screen, name, value) = Web.message(), let arguments = value.asList else { return false }
    return screen.call(name, arguments)
}

@_expose(wasm, "loom_web_teach")
@_cdecl("loom_web_teach")
public func webTeach() -> Bool {
    guard let (screen, name, value) = Web.message() else { return false }
    screen.mock.teach(name, value)
    return true
}

@_expose(wasm, "loom_web_answer")
@_cdecl("loom_web_answer")
public func webAnswer() -> Bool {
    guard let (screen, name, value) = Web.message() else { return false }
    let parts = name.split(separator: "#", maxSplits: 1)
    return screen.mock.answer(parts.first.map(String.init) ?? name, value, to: parts.count > 1 ? Int(parts[1]) ?? 0 : nil)
}

@_expose(wasm, "loom_web_value")
@_cdecl("loom_web_value")
public func webValue() -> Bool {
    guard let (screen, name) = Web.find(Web.input()), let value = screen.runtime.value(of: name) else { return false }
    loom_web_event("value", value.json)
    return true
}

@_expose(wasm, "loom_web_focus")
@_cdecl("loom_web_focus")
public func webFocus() -> Bool {
    let path = Web.input()
    if path.isEmpty { Web.screen?.blur(); return true }
    guard let (screen, id) = Web.find(path) else { return false }
    return screen.focus(on: id, atEnd: true)
}

@_expose(wasm, "loom_web_shake")
@_cdecl("loom_web_shake")
public func webShake() -> Bool {
    guard let (screen, id) = Web.find(Web.input()) else { return false }
    return screen.shake(id)
}

@_expose(wasm, "loom_web_slide")
@_cdecl("loom_web_slide")
public func webSlide() -> Bool {
    guard let (screen, name, value) = Web.message() else { return false }
    let way = value.asList ?? [value, .double(0)]
    screen.slide.ask("", .first(name == "end" ? nil : way.last?.asDouble ?? 0), over: way.first?.asDouble ?? 0)
    return true
}

@_expose(wasm, "loom_web_scrolled")
@_cdecl("loom_web_scrolled")
public func webScrolled() -> Double { Web.find(Web.input()).flatMap { $0.screen.offset(of: $0.name) } ?? -1 }

@_expose(wasm, "loom_web_spot")
@_cdecl("loom_web_spot")
public func webSpot(_ side: UInt32) -> Double {
    guard let main = Web.screen, let area = Spot(main: main, inner: Web.inner).area(Web.input()) else { return .nan }
    return Double([area.minX, area.minY, area.width, area.height][min(Int(side), 3)])
}

@_expose(wasm, "loom_web_size")
@_cdecl("loom_web_size")
public func webSize(_ tall: Bool) -> Double { Double((tall ? Web.screen?.initialSize.height : Web.screen?.initialSize.width) ?? 0) }

@_expose(wasm, "loom_web_measure")
@_cdecl("loom_web_measure")
public func webMeasure(_ tall: Bool, _ width: Double) -> Double {
    guard let size = Web.find(Web.input())?.screen.natural(within: width > 0 ? width : .infinity) else { return 0 }
    return Double(tall ? size.height : size.width)
}

@_expose(wasm, "loom_web_drain")
@_cdecl("loom_web_drain")
public func webDrain() -> Double { DispatchQueue.main.drain() ?? -1 }

@_expose(wasm, "loom_web_frame")
@_cdecl("loom_web_frame")
public func webFrame(_ width: Double, _ height: Double, _ scale: Double, _ time: Double) {
    Web.screen?.frame(CGSize(width: width, height: height), scale: scale, time: time)
}

@_expose(wasm, "loom_web_describe")
@_cdecl("loom_web_describe")
public func webDescribe() { Web.screen?.describe() }

@_expose(wasm, "loom_web_perform")
@_cdecl("loom_web_perform")
public func webPerform(_ id: UInt32, _ part: UInt32, _ action: UInt32, _ value: Double) {
    Web.screen?.perform(UInt64(id), part: part, action: action, value: value, text: Web.input())
}

@_expose(wasm, "loom_web_ring")
@_cdecl("loom_web_ring")
public func webRing(_ id: UInt32, _ part: UInt32) {
    if id == 0 { Web.screen?.unring() } else { Web.screen?.ring(UInt64(id), part: part) }
    loom_host_redraw()
}

@_expose(wasm, "loom_web_mouse")
@_cdecl("loom_web_mouse")
public func webMouse(_ kind: UInt32, _ x: Double, _ y: Double, _ button: UInt32, _ clicks: UInt32, _ modifiers: UInt32) {
    guard let screen = Web.screen else { return }
    let p = CGPoint(x: x, y: y)
    switch kind {
    case 0:
        if button == 0, screen.touching { screen.touching = false }
        screen.move(p, held: button == 1)
    case 1: screen.down(p, button: button, clicks: Int(clicks), modifiers: modifiers)
    case 2: screen.up(p, button: button, clicks: Int(clicks), modifiers: modifiers)
    default: screen.exit()
    }
}

@_expose(wasm, "loom_web_scroll")
@_cdecl("loom_web_scroll")
public func webScroll(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, _ precise: Bool) {
    Web.screen?.scroll(CGPoint(x: x, y: y), dx: dx, dy: dy, precise: precise)
}

@_expose(wasm, "loom_web_touch")
@_cdecl("loom_web_touch")
public func webTouch(_ kind: UInt32, _ x: Double, _ y: Double, _ dx: Double, _ dy: Double) -> UInt32 {
    guard let screen = Web.screen, let kind = Screen.Touch(rawValue: kind) else { return 0 }
    return screen.touch(kind, CGPoint(x: x, y: y), dx: dx, dy: dy)
}

@_expose(wasm, "loom_web_key")
@_cdecl("loom_web_key")
public func webKey(_ modifiers: UInt32) {
    let name = Web.input()
    if Screen.keys.contains(name) { Web.screen?.key(name, modifiers: modifiers) }
}

@_expose(wasm, "loom_web_edit")
@_cdecl("loom_web_edit")
public func webEdit(_ kind: UInt32, _ session: UInt32, _ from: UInt32, _ to: UInt32) {
    Web.screen?.edit(kind, session: session, range: nil, text: Web.input(), selected: range(from, to))
}
#endif
