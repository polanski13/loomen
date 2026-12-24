import Foundation
import LoomCore

struct Words {
    var text: String
    var block: TextBlock
    var old: (block: TextBlock, start: Double, curve: LoomCurve, dy: Double)?

    static func effect(_ name: String, from old: String, to new: String, _ own: LoomCurve?) -> (curve: LoomCurve, dy: Double)? {
        switch name {
        case "": return nil
        case "push": return (Motions.timing("easeOut", 0.22), -1)
        case "pushUp": return (Motions.timing("easeOut", 0.22), 1)
        case "pushNumeric": return (Motions.timing("easeOut", 0.2), (Double(new) ?? 0) >= (Double(old) ?? 0) ? -1 : 1)
        case "textMorph", "stream": return (own ?? Motions.timing("easeInOut", 0.32), 0)
        default: return (own ?? Motions.timing("easeOut", 0.18), 0)
        }
    }
}

extension Motions {
    func words(_ e: Element, _ shown: Shown, _ block: TextBlock, _ content: Typesetter.Content) -> (old: TextBlock, at: Double, dy: Double)? {
        let s = e.style
        guard !s.contentTransition.isEmpty else { return nil }
        guard var words = shown.words else {
            shown.words = Words(text: content.spans.map(\.text).joined(), block: block)
            return nil
        }
        if words.block !== block {
            let text = content.spans.map(\.text).joined()
            if text != words.text, !landing, let effect = Words.effect(s.contentTransition, from: words.text, to: text, s.animationCurve) {
                words.old = (words.block, time, effect.curve, effect.dy)
            }
            (words.text, words.block) = (text, block)
        }
        defer { shown.words = words }
        guard let old = words.old else { return nil }
        guard time < old.start + old.curve.delay + old.curve.duration else { words.old = nil; return nil }
        keep()
        return (old.block, old.curve.progress(at: time - old.start), old.dy)
    }
}
