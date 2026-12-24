import Foundation
import LoomCore

extension Screen {
    func pad(_ root: Element) -> Bool {
        guard let insets, let scroll = Self.scroll(under: root), !scroll.hasStyleContentInsets else { return false }
        let top = CGFloat(insets.top), bottom = CGFloat(insets.bottom)
        guard scroll.contentInsetTop != top || scroll.contentInsetBottom != bottom else { return false }
        scroll.contentInsetTop = top
        scroll.contentInsetBottom = bottom
        scroll.invalidateLayout()
        scroll.forEachDescendant { $0.touched = true }
        return true
    }

    func follow(_ root: Element) -> Bool {
        guard let name = document.meta["scrollState"]?.asString, let scroll = Self.scroll(under: root) else { return false }
        let value = Value.double(Double(scroll.scrollOffset.y - scroll.contentInsetTop))
        guard runtime.value(of: name) != value else { return false }
        runtime.set(name, value)
        return true
    }

    private static func scroll(under e: Element) -> Element? {
        if e.kind == .scroll { return e }
        for child in e.children {
            if let found = scroll(under: child) { return found }
        }
        return nil
    }
}
