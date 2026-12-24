import Foundation
import LoomCore

extension Screen {
    func take(over old: Screen) {
        let secrets = old.runtime.secretSlotNames, before = Dictionary(old.document.state.map { ($0.name, $0.initial) }) { $1 }
        for slot in document.state where before[slot.name] == slot.initial && !secrets.contains(slot.name) { state[slot.name] = old.runtime.value(of: slot.name) }
        let scrolls = Self.scrolls(in: old.runtime.root), first = scrolls.first { !$0.across }
        for scroll in scrolls where scroll.place != 0 {
            if scroll === first { slide.ask("", .first(scroll.place), over: 0) } else if !scroll.style.id.isEmpty { slide.ask(scroll.style.id, .offset(scroll.place), over: 0) }
        }
    }

    private static func scrolls(in e: Element) -> [Element] { (e.kind.isScroll ? [e] : []) + e.children.flatMap(scrolls) }
}
